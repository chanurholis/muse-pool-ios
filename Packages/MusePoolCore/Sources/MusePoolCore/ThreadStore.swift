import Foundation

/// A pool-level conversation. One local thread maps to at most one muse.ai session per account.
public struct PoolThread: Codable, Equatable, Identifiable, Sendable {
    public var id: UUID
    public var title: String
    public var createdAt: Date
    public var updatedAt: Date
    /// muse.ai session id per account. A missing entry means that account has not seen this thread yet.
    public var sessions: [UUID: String]
    /// Index into `messages` up to which each account has the transcript (for hand-over).
    public var synced: [UUID: Int]
    public var messages: [ChatMessage]
    /// Account that answered last; a different next account triggers a hand-over.
    public var lastAccountId: UUID?

    public init(id: UUID = UUID(), title: String, now: Date = Date()) {
        self.id = id
        self.title = title
        self.createdAt = now
        self.updatedAt = now
        self.sessions = [:]
        self.synced = [:]
        self.messages = []
        self.lastAccountId = nil
    }

    public var preview: String {
        messages.last(where: { $0.kind == nil })?.text ?? ""
    }

    /// Transcript lines the target account has not seen, excluding what it produced itself.
    public func handoffPrior(for accountId: UUID, labels: [UUID: String]) -> [HandoffLine] {
        let from = synced[accountId] ?? 0
        guard from < messages.count else { return [] }
        return messages[from...].compactMap { m in
            guard m.kind == nil else { return nil }
            if m.role == "assistant", m.accountId == accountId { return nil }
            let label = m.accountId.flatMap { labels[$0] } ?? m.accountLabel ?? "another account"
            return HandoffLine(role: m.role, accountLabel: label, text: m.text)
        }
    }

    /// True when the next turn will go to another account than the last one that answered.
    public func needsHandoff(to accountId: UUID) -> Bool {
        guard let last = lastAccountId else { return false }
        return last != accountId && (synced[accountId] ?? 0) < messages.count
    }

    public mutating func append(_ m: ChatMessage, now: Date = Date()) {
        messages.append(m)
        updatedAt = now
    }

    public mutating func markSynced(_ accountId: UUID) {
        synced[accountId] = messages.count
    }
}

/// JSON persistence for pool threads (Application Support/MusePool/threads.json, protected like pool.json).
public final class ThreadStore {
    public private(set) var threads: [PoolThread] = []
    public private(set) var fileURL: URL?
    private struct Snapshot: Codable { var version: Int; var threads: [PoolThread] }

    public init() {}

    public static func makeEncoder() -> JSONEncoder {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        return e
    }

    public static func makeDecoder() -> JSONDecoder {
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return d
    }

    public func load(from url: URL) {
        fileURL = url
        guard let data = try? Data(contentsOf: url) else { threads = []; return }
        if let snap = try? ThreadStore.makeDecoder().decode(Snapshot.self, from: data) {
            threads = snap.threads.sorted { $0.updatedAt > $1.updatedAt }
        } else {
            threads = []
        }
    }

    public func save() throws {
        guard let url = fileURL else { return }
        let data = try ThreadStore.makeEncoder().encode(Snapshot(version: 1, threads: threads))
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        var options: Data.WritingOptions = [.atomic]
        #if os(iOS)
        options.insert(.completeFileProtection)
        #endif
        try data.write(to: url, options: options)
    }

    public func thread(_ id: UUID) -> PoolThread? { threads.first { $0.id == id } }

    @discardableResult
    public func create(title: String, now: Date = Date()) -> PoolThread {
        let t = PoolThread(title: title, now: now)
        threads.insert(t, at: 0)
        return t
    }

    public func update(_ t: PoolThread) {
        if let i = threads.firstIndex(where: { $0.id == t.id }) { threads[i] = t } else { threads.insert(t, at: 0) }
        threads.sort { $0.updatedAt > $1.updatedAt }
    }

    public func remove(_ id: UUID) {
        threads.removeAll { $0.id == id }
    }

    /// Drops an account's session mappings when it is deleted; its lines stay in the transcript.
    public func forgetAccount(_ accountId: UUID) {
        for i in threads.indices {
            threads[i].sessions[accountId] = nil
            threads[i].synced[accountId] = nil
            if threads[i].lastAccountId == accountId { threads[i].lastAccountId = nil }
        }
    }

    /// Title used on the muse.ai side, like Muara's "Muara · <title>": here "MusePool · <title>".
    public static func remoteTitle(_ title: String, appName: String = "MusePool") -> String {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        return "\(appName) · \(t.isEmpty ? "Conversation" : String(t.prefix(60)))"
    }
}
