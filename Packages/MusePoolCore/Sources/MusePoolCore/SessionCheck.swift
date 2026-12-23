import Foundation

public struct SessionVerdict: Equatable, Sendable {
    public var state: AccountState
    public var expiresAt: Date?
    public init(state: AccountState, expiresAt: Date?) {
        self.state = state
        self.expiresAt = expiresAt
    }
}

/// Decides whether an account is logged in from its `hatch_sess` cookie alone (Phase 1).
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

    /// "expires in 6 days", "expired 2 hours ago", or "session cookie (no expiry date)".
    public static func expiryText(_ expires: Date?, now: Date = Date()) -> String {
        guard let e = expires else { return "session cookie (no expiry date)" }
        let seconds = e.timeIntervalSince(now)
        let span = describe(abs(seconds))
        return seconds >= 0 ? "expires in \(span)" : "expired \(span) ago"
    }

    private static func describe(_ seconds: TimeInterval) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "less than a minute" }
        if minutes < 60 { return "\(minutes) minute\(minutes == 1 ? "" : "s")" }
        let hours = minutes / 60
        if hours < 48 { return "\(hours) hour\(hours == 1 ? "" : "s")" }
        let days = hours / 24
        if days < 60 { return "\(days) day\(days == 1 ? "" : "s")" }
        return "\(days / 30) bulan"
    }
}
