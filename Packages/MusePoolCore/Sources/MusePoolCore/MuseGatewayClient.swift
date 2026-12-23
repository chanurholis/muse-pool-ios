import Foundation

/// Supplies the cookie header for an account at connect time (Keychain in the app).
public protocol CookieProvider: Sendable {
    func cookieHeader(for accountId: UUID) async throws -> String
}

/// One account's live connection to muse.ai: HTTPS token chain, WebSocket + Noise, gateway calls.
/// Port of what Muara's bridge uses from muse-cli (`connect`, `sessions`, `open`, `history`, `send`,
/// `new_chat`, `approvals`, `approval_decide`).
public actor MuseGatewayClient: MuseBackend {
    public let accountId: UUID
    public let nodeId: String
    private let routes: GatewayRoutes
    private let cookies: CookieProvider
    private let http: HTTPTransport
    private let dialer: GatewayDialer
    private let sleeper: Sleeper
    private var tokens: HatchTokens?
    private var session: GatewaySession?
    public private(set) var knownVmId: String?

    public static let connectDeadline: TimeInterval = 20
    public static let retryStatuses: Set<Int> = [502, 503, 504]

    public init(accountId: UUID, nodeId: String, routes: GatewayRoutes, cookies: CookieProvider,
                http: HTTPTransport, dialer: GatewayDialer, sleeper: Sleeper = RealSleeper(),
                knownVmId: String? = nil, cachedTokens: HatchTokens? = nil) {
        self.accountId = accountId
        self.nodeId = nodeId
        self.routes = routes
        self.cookies = cookies
        self.http = http
        self.dialer = dialer
        self.sleeper = sleeper
        self.knownVmId = knownVmId
        self.tokens = cachedTokens
    }

    public var cachedTokens: HatchTokens? { tokens }
    public var isOnline: Bool {
        get async {
            guard let s = session else { return false }
            return await !s.isClosed
        }
    }

    // MARK: Connect

    private func route(_ method: String) throws -> GatewayRoute {
        try routes.route(method)
    }

    private func ensureSession() async throws -> GatewaySession {
        if let s = session, await !s.isClosed { return s }
        session = nil
        let cookie = try await cookies.cookieHeader(for: accountId)
        var useCached = false
        if let t = tokens, t.isFresh(), knownVmId == nil || knownVmId == t.vmId { useCached = true }
        // Two attempts at most: a stale cached token is refused on the upgrade (401/403), then fresh
        // tokens are fetched once. A refusal of fresh tokens means the login itself is gone.
        for attempt in 0..<2 {
            let toks: HatchTokens
            if useCached, let t = tokens {
                toks = t
            } else {
                toks = try await HatchAuth.connectTokens(cookie: cookie, knownVmId: knownVmId, transport: http)
            }
            do {
                let s = try await dial(tokens: toks, cookie: cookie)
                tokens = toks
                knownVmId = toks.vmId
                session = s
                return s
            } catch let e as GatewayError {
                guard case .gateway(let status, _) = e, status == 401 || status == 403 else { throw e }
                if useCached && attempt == 0 {
                    tokens = nil
                    useCached = false
                    continue
                }
                throw GatewayError.auth("gateway refused the token (HTTP \(status)); login again")
            }
        }
        throw GatewayError.auth("gateway refused the token; login again")
    }

    /// muse-cli `_open_websocket`: retry 502/503/504 at 2 s and 3 s inside a 20 s deadline, waking the VM once.
    private func dial(tokens: HatchTokens, cookie: String) async throws -> GatewaySession {
        let url = HatchAuth.gatewayURL(vmId: tokens.vmId, hatchToken: tokens.hatchToken)
        let headers = ["Origin": "https://muse.ai", "User-Agent": HatchAuth.userAgent]
        let start = Date()
        var woke = false
        let delays: [TimeInterval?] = [2, 3, nil]
        for delay in delays {
            do {
                let socket = try await dialer.dial(url, headers: headers)
                return try await GatewaySession.handshake(vmId: tokens.vmId, socket: socket)
            } catch let e as GatewayError {
                guard case .gateway(let status, _) = e, MuseGatewayClient.retryStatuses.contains(status) else { throw e }
                let elapsed = Date().timeIntervalSince(start)
                if let d = delay, elapsed + d < MuseGatewayClient.connectDeadline {
                    if !woke {
                        woke = true
                        _ = try? await HatchAuth.wakeVm(cookie: cookie, accessToken: tokens.accessToken, vmId: tokens.vmId, transport: http)
                    }
                    try await sleeper.sleep(seconds: d)
                    continue
                }
                throw GatewayError.vmUnavailable("Muse's gateway is temporarily unavailable (HTTP \(status)). Retry in a moment.")
            }
        }
        throw GatewayError.vmUnavailable("gateway unavailable")
    }

    public func connect() async throws -> MuseIdentity {
        let s = try await ensureSession()
        var ident = MuseIdentity(vmId: s.vmId)
        if let r = try? route("identity"), let obj = try? await s.callJSON(route: r, sleeper: sleeper) {
            if let d = obj as? [String: Any] {
                ident.displayName = (d["display_name"] as? String) ?? (d["name"] as? String)
                    ?? ((d["user"] as? [String: Any])?["name"] as? String)
                if let data = try? JSONSerialization.data(withJSONObject: d), data.count < 4000 {
                    ident.raw = Redaction.redact(String(decoding: data, as: UTF8.self))
                }
            }
        }
        return ident
    }

    // MARK: Chat

    public func listSessions(includeArchived: Bool) async throws -> [ChatSession] {
        let s = try await ensureSession()
        let d = try await s.callJSON(route: route("sessions.list"), sleeper: sleeper)
        let rows = ((d as? [String: Any])?["sessions"] as? [[String: Any]]) ?? []
        let sessions = rows.compactMap { ChatSession(raw: $0) }.filter { includeArchived || !$0.archived }
        return ChatSession.sorted(sessions)
    }

    public func startSession(title: String?) async throws -> String {
        let s = try await ensureSession()
        let res = try await s.callJSON(route: route("session.start"),
                                       body: ["method": "/api/session/start",
                                              "params": ["origin": "fresh", "lifecycle": "persistent"]], sleeper: sleeper)
        let d = (res as? [String: Any]) ?? [:]
        guard let sid = (d["session_id"] as? String) ?? (d["id"] as? String), !sid.isEmpty else {
            throw GatewayError.gateway(status: -1, message: "session.start returned no session id")
        }
        if let t = title, !t.isEmpty {
            // The chat exists already, so a failed rename must not hide its id.
            _ = try? await s.callJSON(route: route("session.rename"), body: ["session_id": sid, "title": t], sleeper: sleeper)
        }
        return sid
    }

    public func history(sessionId: String?, limit: Int, beforeSeq: Int64?) async throws -> [ChatMessage] {
        let s = try await ensureSession()
        var body: [String: Any] = ["limit": limit]
        if let sid = sessionId { body["session_id"] = sid }
        if let b = beforeSeq { body["before_seq"] = b }
        let d = try await s.callJSON(route: route("chat.history"), body: body, sleeper: sleeper)
        let events = ((d as? [String: Any])?["chat_events"] as? [[String: Any]]) ?? []
        return events.compactMap { ChatMessage(event: $0) }.sorted { $0.seq < $1.seq }
    }

    /// `chat.stream` is fire-and-forget in muse-cli: the reply is read back from `chat.history`.
    public func send(sessionId: String?, text: String) async throws {
        let s = try await ensureSession()
        var body: [String: Any] = ["items": [["type": "text", "text": text]], "node_id": nodeId, "capabilities": [String: Any]()]
        if let sid = sessionId { body["session_id"] = sid }
        let data = try JSONSerialization.data(withJSONObject: body)
        try await s.fire(route: route("chat.stream"), body: data)
    }

    public func approvals() async throws -> [Approval] {
        let s = try await ensureSession()
        // A hung sentinel must not block the account for the route's 30 s.
        let d = try await s.callJSON(route: route("egress.approvals"), body: [:], timeout: 5, sleeper: sleeper)
        let now = Int64(Date().timeIntervalSince1970 * 1000)
        return Approval.normalize(d, nowMs: now).map { var a = $0; a.accountId = accountId; return a }
    }

    public func decide(_ approval: Approval, option: ApprovalOption) async throws {
        let s = try await ensureSession()
        _ = try await s.callJSON(route: route("egress.approval.decide"), pathParams: ["approval_id": approval.id],
                                 body: approval.decisionBody(option: option), sleeper: sleeper)
    }

    public func unreadCount() async throws -> Int {
        let s = try await ensureSession()
        let d = try await s.callJSON(route: route("chat.unread_count"), sleeper: sleeper)
        let dict = (d as? [String: Any]) ?? [:]
        return ((dict["unread_count"] ?? dict["count"] ?? dict["unread"]) as? NSNumber)?.intValue ?? 0
    }

    public func close() async {
        if let s = session { await s.close() }
        session = nil
    }

    public func forgetTokens() { tokens = nil }
}
