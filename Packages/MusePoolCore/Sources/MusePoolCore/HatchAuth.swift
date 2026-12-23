import Foundation

/// Something that performs one HTTPS request. The app uses URLSession; tests use a fake.
public protocol HTTPTransport: Sendable {
    func send(_ request: URLRequest) async throws -> (data: Data, status: Int)
}

/// Tokens that outlive one connect. muse-cli caches them for 15 minutes.
public struct HatchTokens: Codable, Equatable, Sendable {
    public var vmId: String
    public var accessToken: String
    public var hatchToken: String
    public var fetchedAt: Date

    public static let lifetime: TimeInterval = 15 * 60

    public init(vmId: String, accessToken: String, hatchToken: String, fetchedAt: Date = Date()) {
        self.vmId = vmId
        self.accessToken = accessToken
        self.hatchToken = hatchToken
        self.fetchedAt = fetchedAt
    }

    public func isFresh(now: Date = Date()) -> Bool {
        now.timeIntervalSince(fetchedAt) < HatchTokens.lifetime
    }
}

/// The HTTPS half of a muse.ai connect, ported from muse-cli `gateway.py`:
/// cookie -> access token -> vm_id -> hatch token -> gateway WebSocket URL.
public enum HatchAuth {
    public static let origin = URL(string: "https://muse.ai")!
    public static let authCheck = URL(string: "https://muse.ai/api/auth/check")!
    public static let sessionInfo = URL(string: "https://muse.ai/api/session")!
    public static let hatchToken = URL(string: "https://muse.ai/api/hatch/token")!
    public static let vmWake = URL(string: "https://muse.ai/api/hatch/vm/wake")!
    public static let gatewayHost = "hatch.metaaivm.com"
    public static let appId = "hatch-web"
    /// Safari on iPhone; the web app is what the gateway expects to talk to.
    public static var userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    public static let timeout: TimeInterval = 20

    public static func headers(cookie: String, accessToken: String? = nil) -> [String: String] {
        var h = [
            "User-Agent": userAgent,
            "Referer": "https://muse.ai/",
            "Origin": "https://muse.ai",
            "Sec-Fetch-Site": "same-origin",
            "Sec-Fetch-Mode": "cors",
            "Sec-Fetch-Dest": "empty",
            "Accept": "application/json",
            "Content-Type": "application/json",
            "Cookie": cookie,
        ]
        if let t = accessToken { h["Authorization"] = "Bearer \(t)" }
        return h
    }

    static func request(_ url: URL, method: String, cookie: String, accessToken: String? = nil, json: [String: Any]? = nil) -> URLRequest {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.httpMethod = method
        for (k, v) in headers(cookie: cookie, accessToken: accessToken) { req.setValue(v, forHTTPHeaderField: k) }
        req.httpShouldHandleCookies = false
        if let json = json {
            req.httpBody = try? JSONSerialization.data(withJSONObject: json)
        } else if method == "POST" {
            req.httpBody = Data()
        }
        return req
    }

    public static func accessTokenRequest(cookie: String) -> URLRequest {
        request(authCheck, method: "POST", cookie: cookie)
    }

    public static func sessionInfoRequest(cookie: String) -> URLRequest {
        request(sessionInfo, method: "GET", cookie: cookie)
    }

    public static func hatchTokenRequest(cookie: String, accessToken: String, vmId: String) -> URLRequest {
        request(hatchToken, method: "POST", cookie: cookie, accessToken: accessToken,
                json: ["vmAddress": "wss://\(vmId).metaaivm.com/", "vmName": vmId])
    }

    public static func wakeRequest(cookie: String, accessToken: String, vmId: String, retryCount: Int = 0) -> URLRequest {
        request(vmWake, method: "POST", cookie: cookie, accessToken: accessToken,
                json: ["vm_id": vmId, "retry_count": retryCount])
    }

    public static func gatewayURL(vmId: String, hatchToken: String) -> URL {
        var comps = URLComponents()
        comps.scheme = "wss"
        comps.host = gatewayHost
        comps.path = "/v1/noise"
        // Python quotes the token with safe='' so every reserved character is escaped.
        let token = GatewayRoutes.quote(hatchToken, keepSlash: false)
        comps.percentEncodedQuery = "vm_id=\(GatewayRoutes.quote(vmId, keepSlash: false))&auth_token=\(token)&app_id=\(appId)"
        return comps.url!
    }

    // MARK: Calls

    private static func json(_ data: Data) -> [String: Any]? {
        (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
    }

    private static func snippet(_ data: Data, _ n: Int = 160) -> String {
        String(String(decoding: data, as: UTF8.self).prefix(n))
    }

    public static func fetchAccessToken(cookie: String, transport: HTTPTransport) async throws -> String {
        let (data, status) = try await transport.send(accessTokenRequest(cookie: cookie))
        guard status == 200 else {
            throw GatewayError.auth("auth/check -> \(status) \(snippet(data, 120)) (cookies expired? login again)")
        }
        guard let token = json(data)?["access_token"] as? String, !token.isEmpty else {
            throw GatewayError.auth("auth/check returned no access_token")
        }
        return token
    }

    /// Discovers the personal VM. A reply without `vm_id` means the VM is down, not an auth problem.
    public static func fetchVmId(cookie: String, transport: HTTPTransport) async throws -> String {
        let (data, status) = try await transport.send(sessionInfoRequest(cookie: cookie))
        guard status == 200 else {
            throw GatewayError.auth("api/session -> \(status) (cookies expired? login again)")
        }
        guard let info = json(data) else {
            throw GatewayError.auth("api/session returned non-JSON (\(snippet(data, 80)))")
        }
        guard let vm = info["vm_id"] as? String, !vm.isEmpty else {
            throw GatewayError.vmUnavailable("VM unavailable (\(snippet(data, 160))); retry shortly")
        }
        return vm
    }

    public static func fetchHatchToken(cookie: String, accessToken: String, vmId: String, transport: HTTPTransport) async throws -> String {
        let (data, status) = try await transport.send(hatchTokenRequest(cookie: cookie, accessToken: accessToken, vmId: vmId))
        guard status == 200 else {
            throw GatewayError.auth("hatch/token -> \(status) \(snippet(data))")
        }
        guard let token = json(data)?["token"] as? String, !token.isEmpty else {
            throw GatewayError.auth("hatch/token returned no token")
        }
        return token
    }

    @discardableResult
    public static func wakeVm(cookie: String, accessToken: String, vmId: String, retryCount: Int = 0, transport: HTTPTransport) async throws -> Int {
        let (_, status) = try await transport.send(wakeRequest(cookie: cookie, accessToken: accessToken, vmId: vmId, retryCount: retryCount))
        return status
    }

    /// Full chain. `knownVmId` skips the session lookup, as `MUSE_VM_ID` does in muse-cli.
    public static func connectTokens(cookie: String, knownVmId: String? = nil, transport: HTTPTransport, now: Date = Date()) async throws -> HatchTokens {
        let trimmed = cookie.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw GatewayError.auth("no cookies for this account; login first") }
        let vmId: String
        if let known = knownVmId, !known.isEmpty {
            vmId = known
        } else {
            vmId = try await fetchVmId(cookie: trimmed, transport: transport)
        }
        let access = try await fetchAccessToken(cookie: trimmed, transport: transport)
        let hatch = try await fetchHatchToken(cookie: trimmed, accessToken: access, vmId: vmId, transport: transport)
        return HatchTokens(vmId: vmId, accessToken: access, hatchToken: hatch, fetchedAt: now)
    }
}
