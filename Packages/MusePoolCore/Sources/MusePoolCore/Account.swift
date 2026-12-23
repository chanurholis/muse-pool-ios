import Foundation

/// Account state names follow Muara's `muse_accounts.state` so import/export stays 1:1.
public enum AccountState: String, Codable, CaseIterable, Sendable {
    case new
    case online
    case authNeeded = "auth_needed"
    case offline
    case cooldown
    case error

    /// Short user-facing label (Indonesian).
    public var label: String {
        switch self {
        case .new: return "Belum login"
        case .online: return "Online"
        case .authNeeded: return "Perlu login"
        case .offline: return "Offline"
        case .cooldown: return "Cooldown"
        case .error: return "Error"
        }
    }

    public var needsLogin: Bool { self == .new || self == .authNeeded }
}

public enum AccountSource: String, Codable, Sendable {
    case web, paste, demo, muara
}

public struct Account: Codable, Identifiable, Equatable, Sendable {
    public var id: UUID
    public var label: String
    public var colorIndex: Int
    public var order: Int
    public var enabled: Bool
    public var priority: Int
    public var source: AccountSource
    public var demo: Bool
    public var state: AccountState
    public var lastError: String
    public var cooldownUntil: Date?
    public var turns: Int
    public var errors: Int
    public var lastUsedAt: Date?
    public var createdAt: Date
    /// Expiry of the `hatch_sess` cookie when it is not a session cookie.
    public var sessionExpiresAt: Date?
    public var vmId: String

    public init(id: UUID = UUID(),
                label: String,
                colorIndex: Int = 0,
                order: Int = 0,
                enabled: Bool = true,
                priority: Int = 0,
                source: AccountSource = .web,
                demo: Bool = false,
                state: AccountState = .new,
                lastError: String = "",
                cooldownUntil: Date? = nil,
                turns: Int = 0,
                errors: Int = 0,
                lastUsedAt: Date? = nil,
                createdAt: Date = Date(),
                sessionExpiresAt: Date? = nil,
                vmId: String = "") {
        self.id = id
        self.label = label
        self.colorIndex = colorIndex
        self.order = order
        self.enabled = enabled
        self.priority = priority
        self.source = source
        self.demo = demo
        self.state = state
        self.lastError = lastError
        self.cooldownUntil = cooldownUntil
        self.turns = turns
        self.errors = errors
        self.lastUsedAt = lastUsedAt
        self.createdAt = createdAt
        self.sessionExpiresAt = sessionExpiresAt
        self.vmId = vmId
    }

    // Tolerant decoding: every field but `id` and `label` falls back to a default,
    // so an older or newer file still loads.
    private enum CodingKeys: String, CodingKey {
        case id, label, colorIndex, order, enabled, priority, source, demo, state, lastError
        case cooldownUntil, turns, errors, lastUsedAt, createdAt, sessionExpiresAt, vmId
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        colorIndex = try c.decodeIfPresent(Int.self, forKey: .colorIndex) ?? 0
        order = try c.decodeIfPresent(Int.self, forKey: .order) ?? 0
        enabled = try c.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        priority = try c.decodeIfPresent(Int.self, forKey: .priority) ?? 0
        source = try c.decodeIfPresent(AccountSource.self, forKey: .source) ?? .web
        demo = try c.decodeIfPresent(Bool.self, forKey: .demo) ?? false
        state = try c.decodeIfPresent(AccountState.self, forKey: .state) ?? .new
        lastError = try c.decodeIfPresent(String.self, forKey: .lastError) ?? ""
        cooldownUntil = try c.decodeIfPresent(Date.self, forKey: .cooldownUntil)
        turns = try c.decodeIfPresent(Int.self, forKey: .turns) ?? 0
        errors = try c.decodeIfPresent(Int.self, forKey: .errors) ?? 0
        lastUsedAt = try c.decodeIfPresent(Date.self, forKey: .lastUsedAt)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        sessionExpiresAt = try c.decodeIfPresent(Date.self, forKey: .sessionExpiresAt)
        vmId = try c.decodeIfPresent(String.self, forKey: .vmId) ?? ""
    }

    /// Up to two initials for the avatar ("Tim redaksi" -> "TR", "Kerja" -> "K").
    public var initials: String {
        let words = label.split(whereSeparator: { $0 == " " || $0 == "-" || $0 == "_" })
        let letters = words.prefix(2).compactMap { $0.first }.map { String($0).uppercased() }
        if letters.isEmpty { return "?" }
        return letters.joined()
    }

    /// Enabled and not sitting in a cooldown that has not expired yet.
    public func isAvailable(now: Date = Date()) -> Bool {
        guard enabled else { return false }
        if let until = cooldownUntil, until > now { return false }
        return true
    }

    /// State to display, folding an expired cooldown back into `online`.
    public func displayState(now: Date = Date()) -> AccountState {
        if state == .cooldown, let until = cooldownUntil, until <= now { return .online }
        return state
    }
}
