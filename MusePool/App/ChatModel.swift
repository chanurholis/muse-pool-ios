import Foundation
import Observation
import UIKit
import MusePoolCore

/// Native chat state (Phase 2/3): threads, the running turn, approvals. Talks to the pool through
/// `AppModel` for account state changes.
@MainActor
@Observable
final class ChatModel {
    private(set) var threads: [PoolThread] = []
    var selectedThreadId: UUID?
    private(set) var busyThreadId: UUID?
    private(set) var liveEvents: [TurnEvent] = []
    private(set) var draftText: String?
    private(set) var approvals: [Approval] = []
    private(set) var approvalsError: String?
    var pendingHandoff: PendingHandoff?

    struct PendingHandoff: Identifiable, Equatable {
        let id = UUID()
        var threadId: UUID
        var text: String
        var toAccountId: UUID
        var lines: Int
    }

    let store = ThreadStore()
    let factory: AppBackendFactory
    let engine: TurnEngine
    private unowned let app: AppModel

    init(app: AppModel, nodeId: String) {
        self.app = app
        self.factory = AppBackendFactory(routes: AppBackendFactory.loadRoutes(), nodeId: nodeId)
        self.engine = TurnEngine(factory: factory)
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        store.load(from: base.appendingPathComponent("MusePool", isDirectory: true).appendingPathComponent("threads.json"))
        threads = store.threads
        selectedThreadId = threads.first?.id
    }

    var selectedThread: PoolThread? {
        guard let id = selectedThreadId else { return nil }
        return threads.first { $0.id == id }
    }

    var isBusy: Bool { busyThreadId != nil }

    private func persist() {
        threads = store.threads
        do { try store.save() } catch { Log.pool.error("threads save failed: \(String(describing: error), privacy: .public)") }
    }

    // MARK: Threads

    @discardableResult
    func newThread(title: String? = nil) -> PoolThread {
        let t = store.create(title: title ?? "Conversation \(store.threads.count + 1)")
        persist()
        selectedThreadId = t.id
        return t
    }

    func rename(_ id: UUID, to title: String) {
        guard var t = store.thread(id) else { return }
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        t.title = trimmed
        store.update(t)
        persist()
    }

    func delete(_ id: UUID) {
        store.remove(id)
        persist()
        if selectedThreadId == id { selectedThreadId = threads.first?.id }
    }

    func forgetAccount(_ id: UUID) async {
        store.forgetAccount(id)
        persist()
        await factory.drop(id)
    }

    // MARK: Sending

    /// Starts a turn. In Switch mode the active account is used; a hand-over to a different account than
    /// the last one asks first when `confirmHandoff` is on.
    func send(_ text: String, in threadId: UUID) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, busyThreadId == nil, let thread = store.thread(threadId) else { return }
        let settings = app.settings
        if settings.confirmHandoff {
            let order = PoolRouter.order(accounts: app.accounts, mode: settings.mode, strategy: settings.strategy,
                                         activeId: app.activeId, roundRobin: 0)
            if let first = order.first, thread.needsHandoff(to: first) {
                let labels = Dictionary(uniqueKeysWithValues: app.accounts.map { ($0.id, $0.label) })
                let lines = thread.handoffPrior(for: first, labels: labels).count
                if lines > 0 {
                    pendingHandoff = PendingHandoff(threadId: threadId, text: trimmed, toAccountId: first, lines: lines)
                    return
                }
            }
        }
        run(trimmed, in: threadId)
    }

    func confirmPendingHandoff() {
        guard let p = pendingHandoff else { return }
        pendingHandoff = nil
        run(p.text, in: p.threadId)
    }

    private func run(_ text: String, in threadId: UUID) {
        guard let thread = store.thread(threadId) else { return }
        busyThreadId = threadId
        liveEvents = []
        draftText = nil
        var settings = app.settings
        settings.activeAccountId = app.activeId
        let accounts = app.accounts
        Task { [weak self] in
            guard let self = self else { return }
            let result = await self.engine.run(text: text, thread: thread, accounts: accounts, settings: settings) { [weak self] event in
                await MainActor.run { self?.handle(event) }
            }
            self.finish(result)
        }
    }

    private func handle(_ event: TurnEvent) {
        liveEvents.append(event)
        switch event {
        case .draft(_, let text): draftText = text
        case .reply, .idle: draftText = nil
        case .failover(let from, let to, _):
            if let a = app.account(to), let f = app.account(from) {
                app.toast = Toast(text: "\(f.label) failed, redirected to \(a.label)", colorIndex: a.colorIndex)
            }
        default: break
        }
    }

    private func finish(_ result: TurnEngine.Result) {
        store.update(result.thread)
        persist()
        app.applyOutcomes(result.outcomes)
        if let used = result.usedAccountId, app.settings.mode == .merge, used != app.activeId {
            // Merge mode: the header shows who actually answered.
            app.switchTo(used, announce: false)
        }
        if case .failed(_, let message)? = result.events.last(where: { if case .failed = $0 { return true }; return false }) {
            app.toast = Toast(text: message, colorIndex: nil)
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        }
        busyThreadId = nil
        draftText = nil
        liveEvents = []
    }

    // MARK: Approvals

    func refreshApprovals() async {
        var rows: [Approval] = []
        var firstError: String? = nil
        for account in app.accounts where account.enabled && (account.demo || account.state == .online) {
            let backend = await factory.backend(for: account)
            do {
                rows.append(contentsOf: try await backend.approvals())
            } catch {
                if firstError == nil { firstError = "\(account.label): \(error.localizedDescription)" }
                if let g = error as? GatewayError, case .auth = g { app.markAuthNeeded(account.id, reason: g.message) }
            }
        }
        approvals = rows.sorted { ($0.expiresAtMs ?? .max) < ($1.expiresAtMs ?? .max) }
        approvalsError = firstError
        app.writeWidgetSnapshot(pendingApprovals: rows.count)
    }

    func decide(_ approval: Approval, option: ApprovalOption) async {
        guard let accountId = approval.accountId, let account = app.account(accountId) else { return }
        let backend = await factory.backend(for: account)
        do {
            try await backend.decide(approval, option: option)
            approvals.removeAll { $0.id == approval.id }
            app.toast = Toast(text: "\(option.label) · \(account.label)", colorIndex: account.colorIndex)
        } catch {
            app.toast = Toast(text: "Failed: \(error.localizedDescription)", colorIndex: nil)
        }
    }

    /// Polls approvals every 30 s while the chat tab is visible (bridge: APPROVAL_POLL is 5 s on a desktop).
    func approvalsLoop() async {
        while !Task.isCancelled {
            await refreshApprovals()
            try? await Task.sleep(for: .seconds(30))
        }
    }

    /// Opens the muse.ai thread list of one account (read-only view of what exists on the VM).
    func remoteSessions(for account: Account) async throws -> [ChatSession] {
        let backend = await factory.backend(for: account)
        return try await backend.listSessions(includeArchived: false)
    }
}
