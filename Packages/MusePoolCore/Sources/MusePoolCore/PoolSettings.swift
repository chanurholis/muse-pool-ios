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
    /// Phase 2: talk to the gateway directly instead of showing the muse.ai web app.
    public var nativeChat: Bool
    /// Ask before a turn hands the transcript to another account.
    public var confirmHandoff: Bool
    /// muse-cli `node_id`: identifies this client to the VM. Random, generated once.
    public var nodeId: String

    public static let warmLimitRange = 1...3
    public static let autoLockChoices = [0, 1, 5, 15]

    public init(mode: PoolMode = .switchMode,
                strategy: PoolStrategy = .priority,
                activeAccountId: UUID? = nil,
                openWithAccountId: UUID? = nil,
                warmLimit: Int = 3,
                appLockEnabled: Bool = false,
                autoLockMinutes: Int = 1,
                confirmSwitchInChat: Bool = true,
                nativeChat: Bool = false,
                confirmHandoff: Bool = true,
                nodeId: String = PoolSettings.makeNodeId()) {
        self.mode = mode
        self.strategy = strategy
        self.activeAccountId = activeAccountId
        self.openWithAccountId = openWithAccountId
        self.warmLimit = warmLimit
        self.appLockEnabled = appLockEnabled
        self.autoLockMinutes = autoLockMinutes
        self.confirmSwitchInChat = confirmSwitchInChat
        self.nativeChat = nativeChat
        self.confirmHandoff = confirmHandoff
        self.nodeId = nodeId
    }

    /// 16 hex characters, like `secrets.token_hex(8)` in muse-cli.
    public static func makeNodeId() -> String {
        (0..<8).map { _ in String(format: "%02x", Int.random(in: 0...255)) }.joined()
    }

    private enum CodingKeys: String, CodingKey {
        case mode, strategy, activeAccountId, openWithAccountId, warmLimit
        case appLockEnabled, autoLockMinutes, confirmSwitchInChat, nativeChat, confirmHandoff, nodeId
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
        nativeChat = try c.decodeIfPresent(Bool.self, forKey: .nativeChat) ?? false
        confirmHandoff = try c.decodeIfPresent(Bool.self, forKey: .confirmHandoff) ?? true
        let node = try c.decodeIfPresent(String.self, forKey: .nodeId) ?? ""
        nodeId = node.count == 16 ? node : PoolSettings.makeNodeId()
    }
}
