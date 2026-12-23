import Foundation
import MusePoolCore

/// URLSession-backed HTTPS for the muse.ai token chain.
struct URLSessionHTTPTransport: HTTPTransport {
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieAcceptPolicy = .never
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = HatchAuth.timeout
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    func send(_ request: URLRequest) async throws -> (data: Data, status: Int) {
        let (data, response) = try await URLSessionHTTPTransport.session.data(for: request)
        return (data, (response as? HTTPURLResponse)?.statusCode ?? 0)
    }
}

/// URLSessionWebSocketTask as a `GatewaySocket`.
final class URLSessionGatewaySocket: GatewaySocket, @unchecked Sendable {
    private let task: URLSessionWebSocketTask

    init(task: URLSessionWebSocketTask) { self.task = task }

    func send(_ data: Data) async throws {
        try await task.send(.data(data))
    }

    func receive() async throws -> Data {
        switch try await task.receive() {
        case .data(let d): return d
        case .string(let s): return Data(s.utf8)
        @unknown default: throw GatewayError.protocolError("unknown websocket message")
        }
    }

    func close() async {
        task.cancel(with: .normalClosure, reason: nil)
    }
}

/// Opens the gateway WebSocket. The HTTP status of a refused upgrade is surfaced as
/// `GatewayError.gateway(status:)` so the client can wake the VM and retry (502/503/504) or
/// treat a 401/403 as an expired login.
final class URLSessionDialer: NSObject, GatewayDialer, URLSessionWebSocketDelegate, @unchecked Sendable {
    private var opened: [ObjectIdentifier: CheckedContinuation<Void, Error>] = [:]
    private let lock = NSLock()
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.httpCookieAcceptPolicy = .never
        cfg.httpShouldSetCookies = false
        cfg.timeoutIntervalForRequest = HatchAuth.timeout
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    func dial(_ url: URL, headers: [String: String]) async throws -> GatewaySocket {
        var req = URLRequest(url: url)
        for (k, v) in headers { req.setValue(v, forHTTPHeaderField: k) }
        let task = session.webSocketTask(with: req)
        task.maximumMessageSize = 4 * 1024 * 1024
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            lock.lock()
            opened[ObjectIdentifier(task)] = c
            lock.unlock()
            task.resume()
        }
        return URLSessionGatewaySocket(task: task)
    }

    private func finish(_ task: URLSessionTask, _ result: Result<Void, Error>) {
        lock.lock()
        let c = opened.removeValue(forKey: ObjectIdentifier(task))
        lock.unlock()
        c?.resume(with: result)
    }

    func urlSession(_ session: URLSession, webSocketTask: URLSessionWebSocketTask, didOpenWithProtocol protocol: String?) {
        finish(webSocketTask, .success(()))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let http = task.response as? HTTPURLResponse, http.statusCode != 101 {
            finish(task, .failure(GatewayError.gateway(status: http.statusCode, message: "websocket upgrade refused")))
        } else if let e = error {
            let ns = e as NSError
            if ns.domain == NSURLErrorDomain && ns.code == NSURLErrorTimedOut {
                finish(task, .failure(GatewayError.timeout("gateway connect timed out")))
            } else {
                finish(task, .failure(GatewayError.closed("websocket failed: \(ns.code)")))
            }
        } else {
            finish(task, .failure(GatewayError.closed("websocket closed")))
        }
    }
}

/// Cookie header from the Keychain backup the Phase 1 session check maintains.
struct KeychainCookieProvider: CookieProvider {
    func cookieHeader(for accountId: UUID) async throws -> String {
        guard let header = Keychain.readCookieHeader(accountId: accountId), !header.isEmpty else {
            throw GatewayError.auth("This account has no login cookies yet.")
        }
        return header
    }
}

/// One backend per account for the life of the app: gateway clients keep their tokens and socket;
/// demo accounts get the offline echo backend.
final class AppBackendFactory: MuseBackendFactory, @unchecked Sendable {
    private let lock = NSLock()
    private var backends: [UUID: MuseBackend] = [:]
    private let routes: GatewayRoutes
    private let nodeId: String
    private let dialer = URLSessionDialer()

    init(routes: GatewayRoutes, nodeId: String) {
        self.routes = routes
        self.nodeId = nodeId
    }

    func backend(for account: Account) async -> MuseBackend {
        lock.lock(); defer { lock.unlock() }
        if let b = backends[account.id] { return b }
        let b: MuseBackend
        if account.demo {
            b = DemoBackend(accountId: account.id, label: account.label)
        } else {
            b = MuseGatewayClient(accountId: account.id, nodeId: nodeId, routes: routes,
                                  cookies: KeychainCookieProvider(), http: URLSessionHTTPTransport(),
                                  dialer: dialer, knownVmId: account.vmId.isEmpty ? nil : account.vmId)
        }
        backends[account.id] = b
        return b
    }

    func existing(_ id: UUID) -> MuseBackend? {
        lock.lock(); defer { lock.unlock() }
        return backends[id]
    }

    func drop(_ id: UUID) async {
        lock.lock()
        let b = backends.removeValue(forKey: id)
        lock.unlock()
        await b?.close()
    }

    func closeAll() async {
        lock.lock()
        let all = Array(backends.values)
        lock.unlock()
        for b in all { await b.close() }
    }

    static func loadRoutes() -> GatewayRoutes {
        if let url = Bundle.main.url(forResource: "routes", withExtension: "json"),
           let data = try? Data(contentsOf: url), let r = try? GatewayRoutes(data: data) {
            return r
        }
        Log.pool.error("routes.json missing from bundle; using the built-in minimum")
        return GatewayRoutes(routes: [
            GatewayRoute(method: "identity", http: "GET", path: "/identity"),
            GatewayRoute(method: "sessions.list", http: "GET", path: "/api/session/list"),
            GatewayRoute(method: "session.start", http: "POST", path: "/session/start"),
            GatewayRoute(method: "session.rename", http: "POST", path: "/session/rename"),
            GatewayRoute(method: "chat.history", http: "GET", path: "/chat/history"),
            GatewayRoute(method: "chat.stream", http: "POST", path: "/chat/stream", noiseOnly: true, streamMode: "subscription"),
            GatewayRoute(method: "chat.unread_count", http: "GET", path: "/chat/unread-count"),
            GatewayRoute(method: "egress.approvals", http: "GET", path: "/approvals", service: "sentinel"),
            GatewayRoute(method: "egress.approval.decide", http: "POST", path: "/approvals/{approval_id}/decide", service: "sentinel"),
        ])
    }
}
