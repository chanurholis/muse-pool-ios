import Foundation

/// A WebSocket the gateway session drives. URLSessionWebSocketTask in the app, an in-memory pair in tests.
public protocol GatewaySocket: Sendable {
    func send(_ data: Data) async throws
    func receive() async throws -> Data
    func close() async
}

/// Opens the WebSocket to `wss://hatch.metaaivm.com/v1/noise?...`. Returns the socket, or throws
/// `GatewayError.gateway(status:)` with the upgrade status (502/503/504 mean: wake the VM and retry).
public protocol GatewayDialer: Sendable {
    func dial(_ url: URL, headers: [String: String]) async throws -> GatewaySocket
}

/// One inbound frame routed to the stream that asked for it.
public struct StreamEvent: Equatable, Sendable {
    public enum Kind: Equatable, Sendable {
        case response(status: Int32, headers: [String: String], body: Data, endBody: Bool)
        case bodyChunk(Data, endBody: Bool)
        case reset(code: Int32, reason: String)
    }
    public let streamId: Int64
    public let kind: Kind
}

/// Result of a unary call.
public struct GatewayReply: Equatable, Sendable {
    public var status: Int
    public var headers: [String: String]
    public var body: Data
}

/// Clock the session uses for timeouts (injectable for tests).
public protocol Sleeper: Sendable {
    func sleep(seconds: TimeInterval) async throws
}

public struct RealSleeper: Sleeper {
    public init() {}
    public func sleep(seconds: TimeInterval) async throws {
        try await Task.sleep(nanoseconds: UInt64(max(seconds, 0) * 1_000_000_000))
    }
}

/// Port of muse-cli `Gateway`: Noise handshake over the WebSocket, ServiceRequest/NoiseTransportFrame
/// envelopes, chunk reassembly, and stream correlation. One reader task fans frames out to
/// per-stream continuations, so unary calls and subscriptions can overlap on one connection.
public actor GatewaySession {
    public let vmId: String
    private let socket: GatewaySocket
    private var transport: NoiseTransport
    private var nextStream: Int64 = 1
    private var chunks: [Int64: [UInt32: Data]] = [:]
    private var subscribers: [Int64: AsyncStream<StreamEvent>.Continuation] = [:]
    private var readerTask: Task<Void, Never>?
    private var closedError: GatewayError?
    public private(set) var framesIn = 0
    public private(set) var framesOut = 0

    public static let handshakeTimeout: TimeInterval = 15

    public init(vmId: String, socket: GatewaySocket, transport: NoiseTransport) {
        self.vmId = vmId
        self.socket = socket
        self.transport = transport
    }

    /// Runs the XX handshake as initiator with a fresh static key, like muse-cli (nothing pins the server key).
    public static func handshake(vmId: String, socket: GatewaySocket) async throws -> GatewaySession {
        var hs = NoiseXXHandshake(role: .initiator)
        let m1 = try hs.writeMessage()
        try await socket.send(m1)
        let m2 = try await socket.receive()
        _ = try hs.readMessage(m2)
        let m3 = try hs.writeMessage()
        try await socket.send(m3)
        let transport = try hs.split()
        let session = GatewaySession(vmId: vmId, socket: socket, transport: transport)
        await session.startReader()
        return session
    }

    public var isClosed: Bool { closedError != nil }

    private func startReader() {
        readerTask = Task { [weak self] in
            while let self = self {
                do {
                    let data = try await self.socket.receive()
                    try await self.handleIncoming(data)
                } catch {
                    await self.fail(.closed("gateway connection closed: \(error)"))
                    return
                }
                if Task.isCancelled { return }
            }
        }
    }

    private func fail(_ error: GatewayError) {
        guard closedError == nil else { return }
        closedError = error
        for (_, c) in subscribers { c.finish() }
        subscribers.removeAll()
    }

    public func close() async {
        readerTask?.cancel()
        fail(.closed("closed by app"))
        await socket.close()
    }

    // MARK: Envelopes

    func encodeEnvelope(service: HatchService, frame: Data, chunkId: Int64) -> Data {
        let req = ServiceRequest(service: service, payload: frame).encode()
        return NoiseTransportFrame(chunkId: chunkId, chunkIndex: 0, totalChunks: 1, payload: req).encode()
    }

    private func sendEnvelope(service: HatchService, frame: Data) async throws {
        var id: Int64 = 0
        while id == 0 { id = Int64(bitPattern: UInt64.random(in: UInt64.min...UInt64.max)) }
        let plain = encodeEnvelope(service: service, frame: frame, chunkId: id)
        let cipher = try transport.encrypt(plain)
        framesOut += 1
        do {
            try await socket.send(cipher)
        } catch {
            fail(.closed("send failed: \(error)"))
            throw GatewayError.closed("send failed: \(error)")
        }
    }

    /// Decrypt one transport frame and, once a payload is whole, deliver its ServiceFrame.
    func handleIncoming(_ data: Data) throws {
        let plain: Data
        do { plain = try transport.decrypt(data) } catch {
            throw GatewayError.protocolError("noise decrypt failed")
        }
        let ntf = try NoiseTransportFrame(decoding: plain)
        var payload = ntf.payload ?? Data()
        let total = max(ntf.totalChunks ?? 1, 1)
        if total > 1 {
            let id = ntf.chunkId ?? 0
            var parts = chunks[id] ?? [:]
            parts[ntf.chunkIndex ?? 0] = payload
            guard (0..<total).allSatisfy({ parts[$0] != nil }) else {
                chunks[id] = parts
                return
            }
            chunks[id] = nil
            payload = (0..<total).reduce(into: Data()) { $0.append(parts[$1]!) }
        }
        let sr = try ServiceResponse(decoding: payload)
        let sf = try ServiceFrame(decoding: sr.payload)
        framesIn += 1
        deliver(sf)
    }

    private func deliver(_ sf: ServiceFrame) {
        guard let c = subscribers[sf.streamId] else { return }
        switch sf.kind {
        case .response(let r)?:
            var headers: [String: String] = [:]
            for h in r.headers { headers[h.key.lowercased()] = h.value }
            c.yield(StreamEvent(streamId: sf.streamId, kind: .response(status: r.status, headers: headers, body: r.body, endBody: r.endBody)))
        case .bodyChunk(let b)?:
            c.yield(StreamEvent(streamId: sf.streamId, kind: .bodyChunk(b.data, endBody: b.endBody)))
        case .reset(let r)?:
            c.yield(StreamEvent(streamId: sf.streamId, kind: .reset(code: r.code.rawValue, reason: r.reason)))
            c.finish()
            subscribers[sf.streamId] = nil
        case .request?, nil:
            break
        }
    }

    private func unsubscribe(_ id: Int64) {
        subscribers[id]?.finish()
        subscribers[id] = nil
    }

    // MARK: Requests

    /// Builds the ApplicationRequest for a route (muse-cli `_open`), without sending it.
    public static func buildRequest(route: GatewayRoute, pathParams: [String: String], body: Data?,
                                    query: [(String, String?)], requestId: String) throws -> ApplicationRequest {
        let path = try GatewayRoutes.buildPath(route.path, pathParams: pathParams, query: query)
        var headers = [HatchHeader(key: "x-request-id", value: requestId)]
        let raw = route.requestBody == "empty" ? Data() : (body ?? Data())
        if !raw.isEmpty { headers.append(HatchHeader(key: "content-type", value: "application/json")) }
        return ApplicationRequest(verb: route.http, path: path, headers: headers, body: raw, endBody: true)
    }

    /// Sends a request and returns its stream of events. The caller consumes until done, then the
    /// stream is released.
    public func open(route: GatewayRoute, pathParams: [String: String] = [:], body: Data? = nil,
                     query: [(String, String?)] = []) async throws -> (Int64, AsyncStream<StreamEvent>) {
        if let e = closedError { throw e }
        let req = try GatewaySession.buildRequest(route: route, pathParams: pathParams, body: body, query: query,
                                                  requestId: UUID().uuidString.lowercased())
        let sid = nextStream
        nextStream += 1
        let frame = ServiceFrame(streamId: sid, kind: .request(req)).encode()
        var continuation: AsyncStream<StreamEvent>.Continuation!
        let stream = AsyncStream<StreamEvent>(bufferingPolicy: .unbounded) { continuation = $0 }
        subscribers[sid] = continuation
        do {
            try await sendEnvelope(service: route.hatchService, frame: frame)
        } catch {
            unsubscribe(sid)
            throw error
        }
        return (sid, stream)
    }

    /// Fire-and-forget: muse-cli sends `chat.stream` with `_open` and never reads the reply stream.
    public func fire(route: GatewayRoute, body: Data?) async throws {
        let (sid, _) = try await open(route: route, body: body)
        unsubscribe(sid)
    }

    /// Unary call (muse-cli `_exchange` + `request`). Non-2xx -> `.gateway(status:)`, reset -> `.gateway(-1)`.
    public func request(route: GatewayRoute, pathParams: [String: String] = [:], jsonBody: [String: Any]? = nil,
                        query: [(String, String?)] = [], timeout: TimeInterval? = nil,
                        sleeper: Sleeper = RealSleeper()) async throws -> GatewayReply {
        var query = query
        var bodyData: Data? = nil
        if let b = jsonBody {
            if route.http == "GET" {
                for (k, v) in b.sorted(by: { $0.key < $1.key }) {
                    if let s = v as? String { query.append((k, s)) }
                    else if let n = v as? NSNumber { query.append((k, "\(n)")) }
                    else if v is NSNull { continue }
                    else if let d = try? JSONSerialization.data(withJSONObject: v) { query.append((k, String(decoding: d, as: UTF8.self))) }
                }
            } else {
                bodyData = try JSONSerialization.data(withJSONObject: b)
            }
        }
        let limit = timeout ?? TimeInterval(route.requestTimeoutMs ?? 30_000) / 1000
        let (sid, stream) = try await open(route: route, pathParams: pathParams, body: bodyData, query: query)
        defer { unsubscribe(sid) }
        return try await withThrowingTaskGroup(of: GatewayReply.self) { group in
            group.addTask {
                var status: Int32? = nil
                var headers: [String: String] = [:]
                var body = Data()
                for await ev in stream {
                    switch ev.kind {
                    case .response(let s, let h, let b, let end):
                        status = s
                        headers = h
                        body.append(b)
                        if end { return GatewayReply(status: Int(s), headers: headers, body: body) }
                    case .bodyChunk(let b, let end):
                        guard let s = status else { continue }
                        body.append(b)
                        if end { return GatewayReply(status: Int(s), headers: headers, body: body) }
                    case .reset(let code, let reason):
                        throw GatewayError.gateway(status: -1, message: "stream reset \(code): \(reason)")
                    }
                }
                if let e = await self.closedError { throw e }
                throw GatewayError.closed("stream ended before the response for \(route.method)")
            }
            group.addTask {
                try await sleeper.sleep(seconds: limit)
                throw GatewayError.timeout("no response for \(route.method) within \(Int(limit))s")
            }
            let reply = try await group.next()!
            group.cancelAll()
            return reply
        }
    }

    /// JSON unary call (muse-cli `call_json`): unwraps `result`, maps `{"ok": false}` to an error.
    public func callJSON(route: GatewayRoute, pathParams: [String: String] = [:], body: [String: Any]? = nil,
                         query: [(String, String?)] = [], timeout: TimeInterval? = nil,
                         sleeper: Sleeper = RealSleeper()) async throws -> Any {
        let reply = try await request(route: route, pathParams: pathParams, jsonBody: body, query: query,
                                      timeout: timeout, sleeper: sleeper)
        return try GatewaySession.decodeJSONReply(reply)
    }

    public static func decodeJSONReply(_ reply: GatewayReply) throws -> Any {
        guard (200..<300).contains(reply.status) else {
            let text = String(decoding: reply.body.prefix(500), as: UTF8.self)
            if reply.status == 404 { throw GatewayError.notFound(text) }
            if reply.status == 401 || reply.status == 403 { throw GatewayError.auth("gateway \(reply.status): \(text)") }
            throw GatewayError.gateway(status: reply.status, message: text)
        }
        if reply.body.isEmpty { return [String: Any]() }
        let obj: Any
        do { obj = try JSONSerialization.jsonObject(with: reply.body, options: [.fragmentsAllowed]) } catch {
            throw GatewayError.gateway(status: -1, message: "non-JSON response: \(String(decoding: reply.body.prefix(200), as: UTF8.self))")
        }
        if let d = obj as? [String: Any] {
            if let ok = d["ok"] as? Bool, ok == false {
                let msg = (d["error"] as? String) ?? String(describing: d["error"] ?? "")
                if msg.lowercased().contains("not found") { throw GatewayError.notFound(msg) }
                throw GatewayError.gateway(status: -1, message: "api error: \(msg)")
            }
            if let r = d["result"] { return r }
            return d
        }
        return obj
    }
}
