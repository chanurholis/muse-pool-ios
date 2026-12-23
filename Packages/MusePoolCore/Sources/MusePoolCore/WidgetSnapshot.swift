import Foundation

/// What the Home Screen widget shows: labels, colours and states only. Written by the app into the
/// shared App Group container; never contains cookies, tokens or message text.
public struct WidgetSnapshot: Codable, Equatable, Sendable {
    public struct Row: Codable, Equatable, Identifiable, Sendable {
        public var id: UUID
        public var label: String
        public var initials: String
        public var colorIndex: Int
        public var state: AccountState
        public var isActive: Bool

        public init(id: UUID, label: String, initials: String, colorIndex: Int, state: AccountState, isActive: Bool) {
            self.id = id
            self.label = label
            self.initials = initials
            self.colorIndex = colorIndex
            self.state = state
            self.isActive = isActive
        }
    }

    public var updatedAt: Date
    public var mode: PoolMode
    public var rows: [Row]
    public var pendingApprovals: Int

    public static let appGroup = "group.id.musepool"
    public static let fileName = "widget.json"
    public static let urlScheme = "musepool"

    public init(updatedAt: Date = Date(), mode: PoolMode, rows: [Row], pendingApprovals: Int = 0) {
        self.updatedAt = updatedAt
        self.mode = mode
        self.rows = rows
        self.pendingApprovals = pendingApprovals
    }

    public init(accounts: [Account], settings: PoolSettings, pendingApprovals: Int = 0, now: Date = Date()) {
        self.init(updatedAt: now, mode: settings.mode,
                  rows: accounts.filter { $0.enabled }.sorted { $0.order < $1.order }.map {
                      Row(id: $0.id, label: $0.label, initials: $0.initials, colorIndex: $0.colorIndex,
                          state: $0.displayState(now: now), isActive: $0.id == settings.activeAccountId)
                  }, pendingApprovals: pendingApprovals)
    }

    public var active: Row? { rows.first { $0.isActive } }

    /// The account after the active one, wrapping (what the widget's "berikutnya" link targets).
    public var next: Row? {
        guard rows.count > 1 else { return nil }
        guard let i = rows.firstIndex(where: { $0.isActive }) else { return rows.first }
        return rows[(i + 1) % rows.count]
    }

    public static func switchURL(_ id: UUID) -> URL { URL(string: "\(urlScheme)://switch/\(id.uuidString)")! }
    public static let nextURL = URL(string: "\(urlScheme)://next")!
    public static let approvalsURL = URL(string: "\(urlScheme)://approvals")!

    /// Parses `musepool://switch/<uuid>`, `musepool://next`, `musepool://approvals`.
    public enum Action: Equatable { case switchTo(UUID), next, approvals }

    public static func action(for url: URL) -> Action? {
        guard url.scheme == urlScheme else { return nil }
        switch url.host {
        case "next": return .next
        case "approvals": return .approvals
        case "switch":
            let id = url.pathComponents.dropFirst().first ?? ""
            return UUID(uuidString: id).map { .switchTo($0) }
        default: return nil
        }
    }

    public func encoded() throws -> Data {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return try e.encode(self)
    }

    public static func decode(_ data: Data) throws -> WidgetSnapshot {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try d.decode(WidgetSnapshot.self, from: data)
    }
}
