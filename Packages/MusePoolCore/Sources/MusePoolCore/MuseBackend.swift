import Foundation

/// What one account's connection to muse.ai can do. `MuseGatewayClient` implements it over the
/// Noise gateway; `DemoBackend` answers offline; tests script failures.
public protocol MuseBackend: AnyObject, Sendable {
    var accountId: UUID { get }
    /// Connects if needed. Returns the identity JSON (or nil) and the VM id.
    func connect() async throws -> MuseIdentity
    func listSessions(includeArchived: Bool) async throws -> [ChatSession]
    /// Starts a thread, names it, and returns its session id.
    func startSession(title: String?) async throws -> String
    func history(sessionId: String?, limit: Int, beforeSeq: Int64?) async throws -> [ChatMessage]
    func send(sessionId: String?, text: String) async throws
    func approvals() async throws -> [Approval]
    func decide(_ approval: Approval, option: ApprovalOption) async throws
    func unreadCount() async throws -> Int
    func close() async
}

public struct MuseIdentity: Equatable, Sendable, Codable {
    public var vmId: String
    public var displayName: String?
    public var raw: String?   // compact JSON of the identity reply for diagnostics (no secrets inside)

    public init(vmId: String, displayName: String? = nil, raw: String? = nil) {
        self.vmId = vmId
        self.displayName = displayName
        self.raw = raw
    }
}

/// Resolves the backend for an account (real for cookies, demo for demo accounts).
public protocol MuseBackendFactory: Sendable {
    func backend(for account: Account) async -> MuseBackend
}

/// The reply the pool just received, plus which account answered.
public struct TurnReply: Equatable, Sendable {
    public var accountId: UUID
    public var message: ChatMessage
}

/// An offline Muse used for demo accounts and tests: echoes, with a small delay, and keeps per-session history.
public actor DemoBackend: MuseBackend {
    public let accountId: UUID
    public let label: String
    private var sessions: [String: (title: String, events: [ChatMessage])] = [:]
    private var nextSeq: Int64 = 1
    private var counter = 0
    private let replyDelay: TimeInterval
    /// Scripted failures: popped in order before each call of the named operation.
    private var failures: [String: [GatewayError]] = [:]
    public private(set) var sent: [(sessionId: String?, text: String)] = []
    public private(set) var connected = false
    public var pendingApprovals: [Approval] = []
    public var identityName = "Demo Muse"

    public init(accountId: UUID, label: String, replyDelay: TimeInterval = 0.6) {
        self.accountId = accountId
        self.label = label
        self.replyDelay = replyDelay
    }

    public func failNext(_ op: String, with error: GatewayError) {
        failures[op, default: []].append(error)
    }

    private func maybeFail(_ op: String) throws {
        guard var list = failures[op], !list.isEmpty else { return }
        let e = list.removeFirst()
        failures[op] = list
        throw e
    }

    public func connect() async throws -> MuseIdentity {
        try maybeFail("connect")
        connected = true
        return MuseIdentity(vmId: "demo-\(accountId.uuidString.prefix(8).lowercased())", displayName: identityName)
    }

    public func listSessions(includeArchived: Bool) async throws -> [ChatSession] {
        try maybeFail("listSessions")
        var rows = [ChatSession(sessionId: nil, title: "main chat", isThread: false)]
        for (id, s) in sessions {
            rows.append(ChatSession(sessionId: id, title: s.title, updatedAtMs: s.events.last?.atMs ?? 0))
        }
        return ChatSession.sorted(rows)
    }

    public func startSession(title: String?) async throws -> String {
        try maybeFail("startSession")
        counter += 1
        let id = "demo-session-\(counter)"
        sessions[id] = (title ?? "new conversation", [])
        return id
    }

    private func key(_ sessionId: String?) -> String { sessionId ?? "__main__" }

    public func history(sessionId: String?, limit: Int, beforeSeq: Int64?) async throws -> [ChatMessage] {
        try maybeFail("history")
        if let sid = sessionId, sessions[sid] == nil, sid != "__main__" {
            throw GatewayError.notFound("session \(sid) not found")
        }
        let all = sessions[key(sessionId)]?.events ?? []
        let filtered = beforeSeq.map { b in all.filter { $0.seq < b } } ?? all
        return Array(filtered.suffix(limit))
    }

    public func send(sessionId: String?, text: String) async throws {
        try maybeFail("send")
        let k = key(sessionId)
        if sessions[k] == nil {
            if sessionId != nil { throw GatewayError.notFound("session not found") }
            sessions[k] = ("main chat", [])
        }
        sent.append((sessionId, text))
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        sessions[k]!.events.append(ChatMessage(seq: nextSeq, messageId: "u\(nextSeq)", role: "user", text: text, atMs: now))
        nextSeq += 1
        let seq = nextSeq
        nextSeq += 1
        let reply = DemoBackend.reply(to: text, label: label)
        let delay = replyDelay
        Task { [weak self] in
            if delay > 0 { try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000)) }
            await self?.finish(k, seq: seq, text: reply)
        }
    }

    private func finish(_ k: String, seq: Int64, text: String) {
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        sessions[k]?.events.append(ChatMessage(seq: seq, messageId: "a\(seq)", role: "assistant", text: text, atMs: now, final: true))
    }

    /// Strips a hand-over block so the echo only quotes the fresh question.
    static func reply(to text: String, label: String) -> String {
        var body = text
        if let r = body.range(of: "[End of context]\n\n") {
            body = String(body[r.upperBound...])
            return "(\(label), demo, received context) Continuing: \(body)"
        }
        return "(\(label), demo) You wrote: \(body)"
    }

    public func approvals() async throws -> [Approval] {
        try maybeFail("approvals")
        return pendingApprovals.map { var a = $0; a.accountId = accountId; return a }
    }

    public func decide(_ approval: Approval, option: ApprovalOption) async throws {
        try maybeFail("decide")
        pendingApprovals.removeAll { $0.id == approval.id }
    }

    public func unreadCount() async throws -> Int {
        try maybeFail("unreadCount")
        return 0
    }

    public func close() async { connected = false }

    public func setApprovals(_ rows: [Approval]) { pendingApprovals = rows }
}
