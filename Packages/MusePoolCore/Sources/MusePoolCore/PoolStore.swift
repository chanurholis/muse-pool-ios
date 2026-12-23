import Foundation

public struct PoolSnapshot: Codable, Equatable, Sendable {
    public static let currentVersion = 1
    public var version: Int
    public var accounts: [Account]
    public var settings: PoolSettings

    public init(version: Int = PoolSnapshot.currentVersion, accounts: [Account] = [], settings: PoolSettings = PoolSettings()) {
        self.version = version
        self.accounts = accounts
        self.settings = settings
    }
}

public enum PoolError: LocalizedError, Equatable {
    case limitReached(Int)
    case emptyLabel
    case duplicateLabel(String)
    case notFound

    public var errorDescription: String? {
        switch self {
        case .limitReached(let n): return "The limit of \(n) accounts has been reached."
        case .emptyLabel: return "The account label cannot be empty."
        case .duplicateLabel(let l): return "An account labelled \"\(l)\" already exists."
        case .notFound: return "Account not found."
        }
    }
}

/// The account pool: an ordered list of accounts plus settings, persisted as one JSON file.
/// Not thread-safe on purpose: the app drives it from the main actor.
public final class PoolStore {
    public static let maxAccounts = 10
    public static let colorCount = 8

    public private(set) var accounts: [Account]
    public var settings: PoolSettings
    public let fileURL: URL?

    public init(fileURL: URL?, snapshot: PoolSnapshot = PoolSnapshot()) {
        self.fileURL = fileURL
        self.accounts = snapshot.accounts.sorted { $0.order < $1.order }
        self.settings = snapshot.settings
        renumber()
    }

    /// Loads the file at `url`; a missing or unreadable file yields an empty pool.
    public static func load(from url: URL) -> PoolStore {
        guard let data = try? Data(contentsOf: url) else { return PoolStore(fileURL: url) }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let snap = try? decoder.decode(PoolSnapshot.self, from: data) else {
            return PoolStore(fileURL: url)
        }
        return PoolStore(fileURL: url, snapshot: snap)
    }

    public var snapshot: PoolSnapshot {
        PoolSnapshot(accounts: accounts, settings: settings)
    }

    public static func encode(_ snapshot: PoolSnapshot) throws -> Data {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try encoder.encode(snapshot)
    }

    public func save() throws {
        guard let url = fileURL else { return }
        let data = try PoolStore.encode(snapshot)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try data.write(to: url, options: options)
    }

    // MARK: Accounts

    public func account(id: UUID) -> Account? {
        accounts.first { $0.id == id }
    }

    @discardableResult
    public func add(label: String, colorIndex: Int? = nil, source: AccountSource = .web, demo: Bool = false, now: Date = Date()) throws -> Account {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PoolError.emptyLabel }
        guard accounts.count < PoolStore.maxAccounts else { throw PoolError.limitReached(PoolStore.maxAccounts) }
        if accounts.contains(where: { $0.label.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            throw PoolError.duplicateLabel(trimmed)
        }
        let account = Account(label: trimmed,
                              colorIndex: colorIndex ?? nextColorIndex(),
                              order: accounts.count,
                              source: source,
                              demo: demo,
                              state: demo ? .online : .new,
                              createdAt: now)
        accounts.append(account)
        if settings.activeAccountId == nil { settings.activeAccountId = account.id }
        return account
    }

    public func update(_ account: Account) {
        guard let i = accounts.firstIndex(where: { $0.id == account.id }) else { return }
        accounts[i] = account
    }

    /// Mutates one account in place; returns false when it does not exist.
    @discardableResult
    public func modify(id: UUID, _ body: (inout Account) -> Void) -> Bool {
        guard let i = accounts.firstIndex(where: { $0.id == id }) else { return false }
        body(&accounts[i])
        return true
    }

    /// Removes the account and repairs `activeAccountId` / `openWithAccountId`.
    /// Returns the account that became active, if any changed.
    @discardableResult
    public func remove(id: UUID) -> Account? {
        guard let i = accounts.firstIndex(where: { $0.id == id }) else { return nil }
        let wasActive = settings.activeAccountId == id
        accounts.remove(at: i)
        renumber()
        if settings.openWithAccountId == id { settings.openWithAccountId = nil }
        guard wasActive else { return nil }
        let next = accounts.indices.contains(i) ? accounts[i] : accounts.last
        settings.activeAccountId = next?.id
        return next
    }

    /// Same semantics as SwiftUI's `MutableCollection.move(fromOffsets:toOffset:)`:
    /// `toOffset` is an offset into the array *before* the move.
    public func move(fromOffsets source: IndexSet, toOffset destination: Int) {
        let moving = source.sorted().filter { accounts.indices.contains($0) }.map { accounts[$0] }
        guard !moving.isEmpty else { return }
        var remaining: [Account] = []
        for (i, a) in accounts.enumerated() where !source.contains(i) { remaining.append(a) }
        let removedBefore = source.filter { $0 < destination }.count
        let insertAt = min(max(destination - removedBefore, 0), remaining.count)
        remaining.insert(contentsOf: moving, at: insertAt)
        accounts = remaining
        renumber()
    }

    private func renumber() {
        for i in accounts.indices { accounts[i].order = i }
    }

    /// The colour used by the fewest accounts (ties -> lowest index).
    public func nextColorIndex() -> Int {
        var counts = Array(repeating: 0, count: PoolStore.colorCount)
        for a in accounts where (0..<PoolStore.colorCount).contains(a.colorIndex) { counts[a.colorIndex] += 1 }
        var best = 0
        for i in counts.indices where counts[i] < counts[best] { best = i }
        return best
    }

    // MARK: Active account

    public var activeAccount: Account? {
        guard let id = settings.activeAccountId else { return nil }
        return account(id: id)
    }

    public func setActive(_ id: UUID?, now: Date = Date()) {
        settings.activeAccountId = id
        if let id = id { modify(id: id) { $0.lastUsedAt = now } }
    }

    /// Next (+1) or previous (-1) enabled account in display order, wrapping around.
    public func neighbor(of id: UUID, direction: Int) -> Account? {
        let visible = accounts.filter { $0.enabled }
        guard visible.count > 1, let i = visible.firstIndex(where: { $0.id == id }) else { return nil }
        let j = ((i + direction) % visible.count + visible.count) % visible.count
        return visible[j]
    }

    /// Which account to show on launch: the configured one, else the active one,
    /// else the most recently used, else the first.
    public func accountOnLaunch() -> Account? {
        if let id = settings.openWithAccountId, let a = account(id: id), a.enabled { return a }
        if let a = activeAccount, a.enabled { return a }
        let used = accounts.filter { $0.enabled && $0.lastUsedAt != nil }
            .max { ($0.lastUsedAt ?? .distantPast) < ($1.lastUsedAt ?? .distantPast) }
        return used ?? accounts.first { $0.enabled }
    }

    /// Accounts visible in the quick switcher.
    public var switchable: [Account] {
        accounts.filter { $0.enabled }
    }
}
