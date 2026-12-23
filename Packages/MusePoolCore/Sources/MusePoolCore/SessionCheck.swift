import Foundation

public struct SessionVerdict: Equatable, Sendable {
    public var state: AccountState
    public var expiresAt: Date?
    public init(state: AccountState, expiresAt: Date?) {
        self.state = state
        self.expiresAt = expiresAt
    }
}

/// Decides whether an account is logged in from its `hatch_sess` cookie alone (Fase 1).
public enum SessionCheck {
    public static func evaluate(hatchSessValue: String?, expires: Date?, now: Date = Date()) -> SessionVerdict {
        guard let v = hatchSessValue, !v.trimmingCharacters(in: .whitespaces).isEmpty else {
            return SessionVerdict(state: .authNeeded, expiresAt: nil)
        }
        if let e = expires, e <= now {
            return SessionVerdict(state: .authNeeded, expiresAt: e)
        }
        return SessionVerdict(state: .online, expiresAt: expires)
    }

    /// "habis dalam 6 hari", "habis 2 jam lalu", or "cookie sesi (tanpa tanggal habis)".
    public static func expiryText(_ expires: Date?, now: Date = Date()) -> String {
        guard let e = expires else { return "cookie sesi (tanpa tanggal habis)" }
        let seconds = e.timeIntervalSince(now)
        let span = describe(abs(seconds))
        return seconds >= 0 ? "habis dalam \(span)" : "habis \(span) lalu"
    }

    private static func describe(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "kurang dari semenit" }
        if minutes < 60 { return "\(minutes) menit" }
        let hours = minutes / 60
        if hours < 48 { return "\(hours) jam" }
        let days = hours / 24
        if days < 60 { return "\(days) hari" }
        return "\(days / 30) bulan"
    }
}
