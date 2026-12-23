import Foundation

/// One entry of muse-cli's `routes.json`: gateway method name -> HTTP verb + path (+ service, timeouts).
public struct GatewayRoute: Codable, Equatable, Sendable {
    public var method: String
    public var http: String
    public var path: String
    public var service: String?
    public var channel: String?
    public var noiseOnly: Bool?
    public var streamMode: String?
    public var requestTimeoutMs: Int?
    public var responseIdleTimeoutMs: Int?
    public var requestBody: String?
    public var maxResponseBytes: Int?
    public var responseType: String?
    public var aliases: [String]?

    public init(method: String, http: String, path: String, service: String? = nil, channel: String? = nil,
                noiseOnly: Bool? = nil, streamMode: String? = nil, requestTimeoutMs: Int? = nil,
                responseIdleTimeoutMs: Int? = nil, requestBody: String? = nil, maxResponseBytes: Int? = nil,
                responseType: String? = nil, aliases: [String]? = nil) {
        self.method = method
        self.http = http
        self.path = path
        self.service = service
        self.channel = channel
        self.noiseOnly = noiseOnly
        self.streamMode = streamMode
        self.requestTimeoutMs = requestTimeoutMs
        self.responseIdleTimeoutMs = responseIdleTimeoutMs
        self.requestBody = requestBody
        self.maxResponseBytes = maxResponseBytes
        self.responseType = responseType
        self.aliases = aliases
    }

    public var hatchService: HatchService { HatchService(name: service) }
    public var isSubscription: Bool { streamMode == "subscription" }
}

public enum RouteError: Error, Equatable {
    case unknownMethod(String)
    case missingPathParameters([String])
}

/// Route table + the path/query building of muse-cli `Gateway._open`.
public struct GatewayRoutes: Sendable {
    public let routes: [String: GatewayRoute]

    public init(data: Data) throws {
        let list = try JSONDecoder().decode([GatewayRoute].self, from: data)
        var map: [String: GatewayRoute] = [:]
        for r in list {
            map[r.method] = r
            for alias in r.aliases ?? [] where map[alias] == nil { map[alias] = r }
        }
        routes = map
    }

    public init(routes: [GatewayRoute]) {
        var map: [String: GatewayRoute] = [:]
        for r in routes { map[r.method] = r }
        self.routes = map
    }

    public subscript(method: String) -> GatewayRoute? { routes[method] }

    public func route(_ method: String) throws -> GatewayRoute {
        guard let r = routes[method] else { throw RouteError.unknownMethod(method) }
        return r
    }

    /// Unreserved characters per RFC 3986, what Python's `quote(..., safe="")` keeps.
    private static let unreserved: CharacterSet = {
        var set = CharacterSet.alphanumerics
        set.insert(charactersIn: "-._~")
        return set
    }()

    private static let unreservedWithSlash: CharacterSet = {
        var set = unreserved
        set.insert("/")
        return set
    }()

    static func quote(_ s: String, keepSlash: Bool) -> String {
        s.addingPercentEncoding(withAllowedCharacters: keepSlash ? unreservedWithSlash : unreserved) ?? s
    }

    /// `quote_plus` as `urlencode` applies it: spaces become `+`, `/` is encoded.
    static func quotePlus(_ s: String) -> String {
        var set = unreserved
        set.insert(" ")
        let encoded = s.addingPercentEncoding(withAllowedCharacters: set) ?? s
        return encoded.replacingOccurrences(of: " ", with: "+")
    }

    /// Fills `{k}` / `{*k}` placeholders and appends the query string, exactly like muse-cli.
    public static func buildPath(_ template: String, pathParams: [String: String] = [:],
                                 query: [(String, String?)] = []) throws -> String {
        var path = template
        for (k, v) in pathParams {
            if path.contains("{*\(k)}") {
                var trimmed = v
                while trimmed.hasPrefix("/") { trimmed.removeFirst() }
                path = path.replacingOccurrences(of: "{*\(k)}", with: quote(trimmed, keepSlash: true))
            } else {
                path = path.replacingOccurrences(of: "{\(k)}", with: quote(v, keepSlash: k.hasPrefix("*")))
            }
        }
        let regex = try! NSRegularExpression(pattern: #"\{([^{}]+)\}"#)
        let missing = regex.matches(in: path, range: NSRange(path.startIndex..., in: path)).compactMap { m -> String? in
            guard let r = Range(m.range(at: 1), in: path) else { return nil }
            return String(path[r])
        }
        if !missing.isEmpty { throw RouteError.missingPathParameters(missing) }
        let pairs = query.compactMap { (k, v) -> String? in
            guard let v = v else { return nil }
            return "\(quotePlus(k))=\(quotePlus(v))"
        }
        if !pairs.isEmpty {
            path += (path.contains("?") ? "&" : "?") + pairs.joined(separator: "&")
        }
        return path
    }
}
