import Foundation

/// Error kinds mirror the bridge protocol (`auth`, `not_found`, `gateway`, `timeout`, `bad_request`,
/// `internal`, `closed`) so Muara's cooldown rules apply unchanged.
public enum GatewayError: Error, Equatable {
    case auth(String)
    case vmUnavailable(String)
    case gateway(status: Int, message: String)
    case timeout(String)
    case closed(String)
    case badRequest(String)
    case protocolError(String)
    case notFound(String)
    case internalError(String)

    public var kind: String {
        switch self {
        case .auth: return "auth"
        case .vmUnavailable, .gateway: return "gateway"
        case .timeout: return "timeout"
        case .closed: return "closed"
        case .badRequest: return "bad_request"
        case .protocolError, .internalError: return "internal"
        case .notFound: return "not_found"
        }
    }

    public var status: Int? {
        if case .gateway(let s, _) = self { return s }
        return nil
    }

    public var message: String {
        switch self {
        case .auth(let m), .vmUnavailable(let m), .timeout(let m), .closed(let m), .badRequest(let m),
             .protocolError(let m), .notFound(let m), .internalError(let m):
            return m
        case .gateway(let s, let m):
            return "gateway status=\(s) \(m)"
        }
    }

    /// muse-cli's `is_not_found`: a 404, or an API error that says so.
    public var isNotFound: Bool {
        switch self {
        case .notFound: return true
        case .gateway(let s, let m): return s == 404 || m.lowercased().contains("not found") || m.lowercased().contains("no such session")
        default: return false
        }
    }
}

extension GatewayError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .auth: return "The muse.ai login was rejected or has expired. Log this account in again."
        case .vmUnavailable: return "The Muse VM is unavailable right now. Try again shortly."
        case .gateway(let s, _): return "The gateway refused the request (HTTP \(s))."
        case .timeout: return "The gateway did not answer in time."
        case .closed: return "The gateway connection was lost."
        case .badRequest(let m): return m
        case .protocolError(let m): return "Protocol mismatch: \(m)"
        case .notFound: return "Conversation not found on muse.ai."
        case .internalError(let m): return m
        }
    }
}
