import Foundation

/// Why a turn failed before the message was sent; drives the cooldown (Muara `muse_chat.rs`).
public enum FailureKind: Equatable, Sendable {
    case auth
    case gateway(status: Int)
    case timeout
    case closed
    case spawn
    case internalError
    case notFound
    case badRequest
    case other

    public init(_ error: Error) {
        if let g = error as? GatewayError {
            switch g {
            case .auth: self = .auth
            case .vmUnavailable: self = .gateway(status: 503)
            case .gateway(let s, _): self = .gateway(status: s)
            case .timeout: self = .timeout
            case .closed: self = .closed
            case .badRequest: self = .badRequest
            case .protocolError, .internalError: self = .internalError
            case .notFound: self = .notFound
            }
        } else if (error as NSError).domain == NSURLErrorDomain {
            self = (error as NSError).code == NSURLErrorTimedOut ? .timeout : .closed
        } else {
            self = .other
        }
    }
}

public enum Cooldown {
    /// Seconds an account rests after a failure: auth 600, 429 -> 120, 5xx -> 30, timeout/closed/spawn/internal -> 30.
    public static func seconds(for failure: FailureKind) -> TimeInterval {
        switch failure {
        case .auth: return 600
        case .gateway(let status):
            if status == 429 { return 120 }
            if status >= 500 { return 30 }
            return 0
        case .timeout, .closed, .spawn, .internalError: return 30
        case .notFound, .badRequest, .other: return 0
        }
    }

    /// Short Indonesian reason for the "Dialihkan dari Akun A: …" note.
    public static func reason(for failure: FailureKind) -> String {
        switch failure {
        case .auth: return "login kedaluwarsa"
        case .gateway(let s):
            if s == 429 { return "terlalu banyak permintaan (429)" }
            if s >= 500 { return "gateway bermasalah (\(s))" }
            return "gateway menolak (\(s))"
        case .timeout: return "tidak menjawab"
        case .closed: return "koneksi terputus"
        case .spawn: return "gagal memulai"
        case .internalError: return "kesalahan internal"
        case .notFound: return "percakapan tidak ditemukan"
        case .badRequest: return "permintaan tidak valid"
        case .other: return "gagal"
        }
    }
}

/// Which accounts may take the next turn, in order (Muara `muse_chat::order`).
public enum PoolRouter {
    public static func order(accounts: [Account], mode: PoolMode, strategy: PoolStrategy,
                             activeId: UUID?, roundRobin: Int, now: Date = Date()) -> [UUID] {
        let available = accounts
            .sorted { $0.order < $1.order }
            .filter { $0.isAvailable(now: now) }
        switch mode {
        case .switchMode:
            guard let id = activeId, available.contains(where: { $0.id == id }) else { return [] }
            return [id]
        case .merge:
            guard !available.isEmpty else { return [] }
            switch strategy {
            case .priority:
                return available.sorted { a, b in
                    if a.priority != b.priority { return a.priority < b.priority }
                    let la = a.lastUsedAt ?? .distantPast
                    let lb = b.lastUsedAt ?? .distantPast
                    if la != lb { return la < lb }
                    return a.order < b.order
                }.map { $0.id }
            case .roundRobin:
                let n = available.count
                let start = ((roundRobin % n) + n) % n
                return (0..<n).map { available[(start + $0) % n].id }
            }
        }
    }
}
