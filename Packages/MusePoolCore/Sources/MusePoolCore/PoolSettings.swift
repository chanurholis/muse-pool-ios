import Foundation

/// Values match Muara's `settings` rows (`muse_mode`, `muse_strategy`).
public enum PoolMode: String, Codable, CaseIterable, Sendable {
    case switchMode = "switch"
    case merge
}

public enum PoolStrategy: String, Codable, CaseIterable, Sendable {
    case priority
    case roundRobin = "round_robin"
}

public struct PoolSettings: Codable, Equatable, Sendable {
    public var mode: PoolMode
    public var strategy: PoolStrategy
    public var activeAccountId: UUID?
    /// `nil` = open with the account used last.
    public var openWithAccountId: UUID?
    /// How many account web views stay alive at once (1...3).
    public var warmLimit: Int
    public var appLockEnabled: Bool
    /// Lock again after this many minutes in the background (0 = immediately).
    public var autoLockMinutes: Int
    public var confirmSwitchInChat: Bool

    public static let warmLimitRange = 1...3
    public static let autoLockChoices = [0, 1, 5, 15]

    public init(mode: PoolMode = .switchMode,
                strategy: PoolStrategy = .priority,
                activeAccountId: UUID? = nil,
                openWithAccountId: UUID? = nil,
                warmLimit: Int = 3,
                appLockEnabled: Bool = false,
                autoLockMinutes: Int = 1,
                confirmSwitchInChat: Bool = true) {
        self.mode = mode
        self.strategy = strategy
        self.activeAccountId = activeAccountId
        self.openWithAccountId = openWithAccountId
        self.warmLimit = warmLimit
        self.appLockEnabled = appLockEnabled
        self.autoLockMinutes = autoLockMinutes
        self.confirmSwitchInChat = confirmSwitchInChat
    }

    private enum CodingKeys: String, CodingKey {
        case mode, strategy, activeAccountId, openWithAccountId, warmLimit
        case appLockEnabled, autoLockMinutes, confirmSwitchInChat
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decodeIfPresent(PoolMode.self, forKey: .mode) ?? .switchMode
        strategy = try c.decodeIfPresent(PoolStrategy.self, forKey: .strategy) ?? .priority
        activeAccountId = try c.decodeIfPresent(UUID.self, forKey: .activeAccountId)
        openWithAccountId = try c.decodeIfPresent(UUID.self, forKey: .openWithAccountId)
        let warm = try c.decodeIfPresent(Int.self, forKey: .warmLimit) ?? 3
        warmLimit = min(max(warm, PoolSettings.warmLimitRange.lowerBound), PoolSettings.warmLimitRange.upperBound)
        appLockEnabled = try c.decodeIfPresent(Bool.self, forKey: .appLockEnabled) ?? false
        autoLockMinutes = try c.decodeIfPresent(Int.self, forKey: .autoLockMinutes) ?? 1
        confirmSwitchInChat = try c.decodeIfPresent(Bool.self, forKey: .confirmSwitchInChat) ?? true
    }
}
