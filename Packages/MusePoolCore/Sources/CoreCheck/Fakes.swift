import Foundation
import MusePoolCore

// MARK: In-memory socket pair

/// A thread-safe async queue of frames.
final class Mailbox: @unchecked Sendable {
    private let lock = NSLock()
    private var buffer: [Data] = []
    private var waiters: [CheckedContinuation<Data, Error>] = []
    private var closed = false

    func push(_ d: Data) {
        lock.lock()
        if let w = waiters.first {
            waiters.removeFirst()
            lock.unlock()
            w.resume(returning: d)
            return
        }
        buffer.append(d)
        lock.unlock()
    }

    func pop() async throws -> Data {
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Data, Error>) in
            lock.lock()
            if !buffer.isEmpty {
                let d = buffer.removeFirst()
                lock.unlock()
                c.resume(returning: d)
            } else if closed {
                lock.unlock()
                c.resume(throwing: GatewayError.closed("pipe closed"))
            } else {
                waiters.append(c)
                lock.unlock()
            }
        }
    }

    func close() {
        lock.lock()
        closed = true
        let ws = waiters
        waiters.removeAll()
        lock.unlock()
        for w in ws { w.resume(throwing: GatewayError.closed("pipe closed")) }
    }
}

struct PipeSocket: GatewaySocket {
    let inbox: Mailbox
    let outbox: Mailbox

    func send(_ data: Data) async throws { outbox.push(data) }
    func receive() async throws -> Data { try await inbox.pop() }
    func close() async { inbox.close(); outbox.close() }

    static func pair() -> (PipeSocket, PipeSocket) {
        let a = Mailbox(), b = Mailbox()
        return (PipeSocket(inbox: a, outbox: b), PipeSocket(inbox: b, outbox: a))
    }
}

// MARK: Fake gateway (the VM side)

/// Emulates the per-VM daemon behind hatch.metaaivm.com: Noise responder, envelope parsing, a JSON router.
actor FakeGateway {
    struct Seen: Sendable { let service: HatchService; let request: ApplicationRequest; let streamId: Int64 }

    let socket: PipeSocket
    private var transport: NoiseTransport?
    private(set) var seen: [Seen] = []
    var events: [[String: Any]] = []
    var sessions: [[String: Any]] = [["session_id": "main", "is_primary": true, "title": "Topik hari ini", "updated_at_ms": 5]]
    var approvals: [[String: Any]] = []
    var decided: [(String, [String: Any])] = []
    var nextSeq: Int64 = 1
    var replyText = "Halo dari VM palsu"
    /// Paths that never get an answer (for timeout tests).
    var silentPaths: Set<String> = []
    var chunkBodies = false

    init(socket: PipeSocket) { self.socket = socket }

    func run() async {
        var hs = NoiseXXHandshake(role: .responder)
        do {
            _ = try hs.readMessage(try await socket.receive())
            try await socket.send(try hs.writeMessage())
            _ = try hs.readMessage(try await socket.receive())
            transport = try hs.split()
        } catch { return }
        while true {
            guard let data = try? await socket.receive() else { return }
            do {
                let plain = try transport!.decrypt(data)
                let ntf = try NoiseTransportFrame(decoding: plain)
                let sr = try ServiceRequest(decoding: ntf.payload ?? Data())
                let sf = try ServiceFrame(decoding: sr.payload)
                guard case .request(let req)? = sf.kind else { continue }
                seen.append(Seen(service: sr.service, request: req, streamId: sf.streamId))
                let pathOnly = String(req.path.split(separator: "?", maxSplits: 1).first ?? "")
                if silentPaths.contains(pathOnly) { continue }
                for frame in handle(service: sr.service, req: req, streamId: sf.streamId) {
                    try await reply(frame)
                }
            } catch {
                return
            }
        }
    }

    func reply(_ sf: ServiceFrame) async throws {
        let payload = ServiceResponse(payload: sf.encode()).encode()
        let maxChunk = 60_000
        if payload.count <= maxChunk {
            let ntf = NoiseTransportFrame(chunkId: 1, chunkIndex: 0, totalChunks: 1, payload: payload).encode()
            try await socket.send(try transport!.encrypt(ntf))
            return
        }
        let id = Int64.random(in: 1...Int64.max)
        var parts: [Data] = []
        var i = 0
        while i < payload.count {
            parts.append(payload.subdata(in: i..<min(i + maxChunk, payload.count)))
            i += maxChunk
        }
        for (idx, p) in parts.enumerated() {
            let ntf = NoiseTransportFrame(chunkId: id, chunkIndex: UInt32(idx), totalChunks: UInt32(parts.count), payload: p).encode()
            try await socket.send(try transport!.encrypt(ntf))
        }
    }

    /// Encrypts an already-built NoiseTransportFrame and sends it (for feeding python-made fixtures).
    func sendRaw(_ ntf: Data) async throws {
        try await socket.send(try transport!.encrypt(ntf))
    }

    func setChunkBodies(_ on: Bool) { chunkBodies = on }
    func silence(_ path: String) { silentPaths.insert(path) }
    func setApprovals(_ rows: [[String: Any]]) { approvals = rows }

    private func json(_ obj: Any) -> Data { try! JSONSerialization.data(withJSONObject: obj) }

    private func ok(_ sid: Int64, _ obj: Any) -> [ServiceFrame] {
        let body = json(["ok": true, "result": obj])
        if chunkBodies {
            return [ServiceFrame(streamId: sid, kind: .response(ApplicationResponse(status: 200, headers: [HatchHeader(key: "Content-Type", value: "application/json")], body: body.prefix(3), endBody: false))),
                    ServiceFrame(streamId: sid, kind: .bodyChunk(BodyChunk(data: body.dropFirst(3), endBody: true)))]
        }
        return [ServiceFrame(streamId: sid, kind: .response(ApplicationResponse(status: 200, headers: [HatchHeader(key: "Content-Type", value: "application/json")], body: body, endBody: true)))]
    }

    private func status(_ sid: Int64, _ code: Int32, _ text: String) -> [ServiceFrame] {
        [ServiceFrame(streamId: sid, kind: .response(ApplicationResponse(status: code, body: Data(text.utf8), endBody: true)))]
    }

    private func body(_ req: ApplicationRequest) -> [String: Any] {
        (try? JSONSerialization.jsonObject(with: req.body)) as? [String: Any] ?? [:]
    }

    private func query(_ req: ApplicationRequest) -> [String: String] {
        guard let q = req.path.split(separator: "?", maxSplits: 1).dropFirst().first else { return [:] }
        var out: [String: String] = [:]
        for pair in q.split(separator: "&") {
            let kv = pair.split(separator: "=", maxSplits: 1).map { String($0).replacingOccurrences(of: "+", with: " ").removingPercentEncoding ?? String($0) }
            if kv.count == 2 { out[kv[0]] = kv[1] }
        }
        return out
    }

    func addEvent(role: String, text: String, sessionId: String?, final: Bool = true, selfRef: Bool = false) {
        let mid = "m\(nextSeq)"
        var payload: [String: Any] = ["role": role, "display_text": "\u{2068}\(text)\u{2069}", "message_id": mid]
        if final && role == "assistant" { payload["status"] = "completed" }
        if selfRef { payload["reply_to_message_id"] = mid }
        events.append(["event_name": "message.\(role)", "seq": nextSeq, "payload": payload, "occurred_at_ms": 1_700_000_000_000 + nextSeq,
                       "session_id": sessionId ?? "main"])
        nextSeq += 1
    }

    private func handle(service: HatchService, req: ApplicationRequest, streamId sid: Int64) -> [ServiceFrame] {
        let path = String(req.path.split(separator: "?", maxSplits: 1).first ?? "")
        switch (service, req.verb, path) {
        case (.daemon, "GET", "/identity"):
            return ok(sid, ["display_name": "Pengguna Palsu", "vm_id": "vm-fake"])
        case (.daemon, "GET", "/api/session/list"):
            return ok(sid, ["sessions": sessions])
        case (.daemon, "POST", "/session/start"):
            let id = "s\(sessions.count)"
            sessions.append(["session_id": id, "is_thread": true, "title": "untitled", "updated_at_ms": 10])
            return ok(sid, ["session_id": id])
        case (.daemon, "POST", "/session/rename"):
            let b = body(req)
            if let i = sessions.firstIndex(where: { ($0["session_id"] as? String) == (b["session_id"] as? String) }) {
                sessions[i]["title"] = b["title"]
            }
            return ok(sid, ["ok": true])
        case (.daemon, "GET", "/chat/history"):
            let q = query(req)
            let session = q["session_id"]
            if let s = session, !sessions.contains(where: { ($0["session_id"] as? String) == s }) {
                return status(sid, 404, "{\"ok\":false,\"error\":\"session not found\"}")
            }
            let limit = Int(q["limit"] ?? "40") ?? 40
            let rows = events.filter { ($0["session_id"] as? String) == (session ?? "main") }
            return ok(sid, ["chat_events": Array(rows.suffix(limit))])
        case (.daemon, "POST", "/chat/stream"):
            let b = body(req)
            let items = (b["items"] as? [[String: Any]]) ?? []
            let text = (items.first?["text"] as? String) ?? ""
            let session = b["session_id"] as? String
            addEvent(role: "user", text: text, sessionId: session)
            addEvent(role: "assistant", text: replyText, sessionId: session)
            return []   // muse-cli never reads this stream
        case (.daemon, "GET", "/chat/unread-count"):
            return ok(sid, ["unread_count": 2])
        case (.sentinel, "GET", "/approvals"):
            return ok(sid, ["pending_approvals": approvals])
        case (.sentinel, "POST", _) where path.hasPrefix("/approvals/") && path.hasSuffix("/decide"):
            let aid = path.dropFirst("/approvals/".count).dropLast("/decide".count)
            decided.append((String(aid), body(req)))
            approvals.removeAll { ($0["approval_id"] as? String) == String(aid) }
            return ok(sid, ["ok": true])
        default:
            return status(sid, 404, "no route \(req.verb) \(path)")
        }
    }
}

// MARK: Dialer / HTTP fakes

enum DialOutcome { case status(Int), connect, closedSocket }

final class FakeDialer: GatewayDialer, @unchecked Sendable {
    private let lock = NSLock()
    var script: [DialOutcome]
    private(set) var urls: [URL] = []
    private(set) var gateways: [FakeGateway] = []
    var configure: @Sendable (FakeGateway) async -> Void = { _ in }

    init(_ script: [DialOutcome]) { self.script = script }

    private func nextOutcome(_ url: URL) -> DialOutcome {
        lock.lock(); defer { lock.unlock() }
        urls.append(url)
        return script.isEmpty ? .connect : script.removeFirst()
    }

    private func remember(_ gw: FakeGateway) {
        lock.lock(); defer { lock.unlock() }
        gateways.append(gw)
    }

    func dial(_ url: URL, headers: [String: String]) async throws -> GatewaySocket {
        let next = nextOutcome(url)
        switch next {
        case .status(let s):
            throw GatewayError.gateway(status: s, message: "upgrade failed")
        case .closedSocket:
            let (client, server) = PipeSocket.pair()
            await server.close()
            return client
        case .connect:
            let (client, server) = PipeSocket.pair()
            let gw = FakeGateway(socket: server)
            await configure(gw)
            remember(gw)
            Task { await gw.run() }
            return client
        }
    }

    var lastGateway: FakeGateway? { lock.lock(); defer { lock.unlock() }; return gateways.last }
}

final class FakeHTTP: HTTPTransport, @unchecked Sendable {
    private let lock = NSLock()
    var responses: [String: (Int, String)]
    private(set) var requests: [URLRequest] = []

    init(_ responses: [String: (Int, String)]) { self.responses = responses }

    private func record(_ request: URLRequest) -> (Int, String)? {
        lock.lock(); defer { lock.unlock() }
        requests.append(request)
        return responses[request.url!.path]
    }

    func send(_ request: URLRequest) async throws -> (data: Data, status: Int) {
        guard let (status, body) = record(request) else { return (Data(), 404) }
        return (Data(body.utf8), status)
    }

    var seenRequests: [URLRequest] { lock.lock(); defer { lock.unlock() }; return requests }
}

struct FixedCookies: CookieProvider {
    var header: String
    var failing = false
    func cookieHeader(for accountId: UUID) async throws -> String {
        if failing { throw GatewayError.auth("no cookie") }
        return header
    }
}

struct FastSleeper: Sleeper {
    /// Scales every sleep so timeouts stay deterministic but short.
    var scale: Double = 0.01
    func sleep(seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(seconds * scale, 0.001) * 1_000_000_000))
    }
}

/// Backend factory for TurnEngine tests: demo backends per account, scripted failures.
final class DemoFactory: MuseBackendFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var backends: [UUID: DemoBackend] = [:]
    var replyDelay: TimeInterval = 0.05

    private func lookup(_ account: Account) -> MuseBackend {
        lock.lock(); defer { lock.unlock() }
        if let b = backends[account.id] { return b }
        let b = DemoBackend(accountId: account.id, label: account.label, replyDelay: replyDelay)
        backends[account.id] = b
        return b
    }

    func backend(for account: Account) async -> MuseBackend { lookup(account) }

    func demo(_ id: UUID) -> DemoBackend { lock.lock(); defer { lock.unlock() }; return backends[id]! }
}

// MARK: Python peer (interop)

/// Runs scripts/interop/*.py with the muse-cli python, speaking length-prefixed frames over pipes.
final class PythonPeer {
    let process = Process()
    let stdin = Pipe()
    let stdout = Pipe()
    let stderr = Pipe()

    init?(script: String, args: [String], env: [String: String] = [:]) {
        guard let py = ProcessInfo.processInfo.environment["MUSEPOOL_PYTHON"],
              let repo = ProcessInfo.processInfo.environment["MUSEPOOL_REPO"],
              FileManager.default.isExecutableFile(atPath: py) else { return nil }
        process.executableURL = URL(fileURLWithPath: py)
        process.arguments = ["-I", "\(repo)/scripts/interop/\(script)"] + args
        var e = ProcessInfo.processInfo.environment
        for (k, v) in env { e[k] = v }
        process.environment = e
        process.standardInput = stdin
        process.standardOutput = stdout
        process.standardError = stderr
        do { try process.run() } catch { return nil }
    }

    func write(_ d: Data) {
        var n = UInt32(d.count).bigEndian
        var head = Data()
        withUnsafeBytes(of: &n) { head.append(contentsOf: $0) }
        stdin.fileHandleForWriting.write(head + d)
    }

    func read() -> Data? {
        let head = stdout.fileHandleForReading.readData(ofLength: 4)
        guard head.count == 4 else { return nil }
        let n = head.withUnsafeBytes { $0.load(as: UInt32.self).bigEndian }
        var out = Data()
        while out.count < Int(n) {
            let chunk = stdout.fileHandleForReading.readData(ofLength: Int(n) - out.count)
            if chunk.isEmpty { return nil }
            out.append(chunk)
        }
        return out
    }

    func finish() -> (Int32, String) {
        stdin.fileHandleForWriting.closeFile()
        process.waitUntilExit()
        let err = String(decoding: stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (process.terminationStatus, err)
    }

    static func runOnce(script: String, args: [String], env: [String: String] = [:]) -> (Int32, String, String)? {
        guard let peer = PythonPeer(script: script, args: args, env: env) else { return nil }
        peer.stdin.fileHandleForWriting.closeFile()
        let out = peer.stdout.fileHandleForReading.readDataToEndOfFile()
        peer.process.waitUntilExit()
        let err = String(decoding: peer.stderr.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        return (peer.process.terminationStatus, String(decoding: out, as: UTF8.self), err)
    }
}

func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }
func unhex(_ s: String) -> Data {
    var d = Data(capacity: s.count / 2)
    var i = s.startIndex
    while i < s.endIndex {
        let j = s.index(i, offsetBy: 2)
        d.append(UInt8(s[i..<j], radix: 16)!)
        i = j
    }
    return d
}

/// Runs an async test body from the synchronous check script.
func runAsync(_ body: @escaping @Sendable () async -> Void) {
    let group = DispatchGroup()
    group.enter()
    Task.detached {
        await body()
        group.leave()
    }
    group.wait()
}
