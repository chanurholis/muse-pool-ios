import Foundation
import Observation
import UIKit
import WebKit
import MusePoolCore

struct Toast: Equatable {
    let id = UUID()
    var text: String
    var colorIndex: Int?
}

/// One modal at a time; `present(_:)` swaps safely.
enum Presented: Identifiable, Equatable {
    case switcher
    case add
    case login(Account)
    case paste(Account)
    case approvals
    case importBundle

    var id: String {
        switch self {
        case .switcher: return "switcher"
        case .add: return "add"
        case .login(let a): return "login-\(a.id.uuidString)"
        case .paste(let a): return "paste-\(a.id.uuidString)"
        case .approvals: return "approvals"
        case .importBundle: return "import"
        }
    }
}

/// Single source of truth for the UI. Owns the pool store, the warm web views and all account actions.
@MainActor
@Observable
final class AppModel {
    private(set) var accounts: [Account] = []
    var settings: PoolSettings {
        didSet {
            guard settings != oldValue else { return }
            store.settings = settings
            web.warmLimit = settings.warmLimit
            save()
        }
    }
    private(set) var activeId: UUID?
    var toast: Toast?
    var isLocked = false
    var presented: Presented?

    let store: PoolStore
    let web = WebViewCache()
    /// Fase 2/3: native chat, approvals, turn engine. Created once; owns the gateway clients.
    private(set) var chat: ChatModel!

    private var backgroundedAt: Date?
    private var checking: Set<UUID> = []

    init(store: PoolStore) {
        self.store = store
        self.settings = store.settings
        self.accounts = store.accounts
        self.activeId = store.accountOnLaunch()?.id
        self.isLocked = store.settings.appLockEnabled
        self.web.warmLimit = store.settings.warmLimit
        self.web.onNavigationFailure = { [weak self] id, error in self?.navigationFailed(id, error) }
        if let id = activeId { store.setActive(id) }
        self.chat = ChatModel(app: self, nodeId: store.settings.nodeId)
        syncFromStore()
    }

    static func makeDefault() -> AppModel {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appendingPathComponent("MusePool", isDirectory: true).appendingPathComponent("pool.json")
        return AppModel(store: PoolStore.load(from: url))
    }

    // MARK: Derived

    var activeAccount: Account? {
        guard let id = activeId else { return nil }
        return accounts.first { $0.id == id }
    }

    var switchable: [Account] { accounts.filter { $0.enabled } }

    func account(_ id: UUID) -> Account? { accounts.first { $0.id == id } }

    // MARK: Persistence

    private func syncFromStore() {
        accounts = store.accounts
        if settings != store.settings { settings = store.settings } // didSet saves
        else { save() }
    }

    private func save() {
        do { try store.save() } catch {
            Log.pool.error("save failed: \(String(describing: error), privacy: .public)")
        }
        writeWidgetSnapshot(pendingApprovals: chat?.approvals.count ?? 0)
    }

    /// Labels, colours and states for the widget and Shortcuts (never cookies or text).
    func writeWidgetSnapshot(pendingApprovals: Int) {
        WidgetStore.write(WidgetSnapshot(accounts: accounts, settings: settings, pendingApprovals: pendingApprovals))
    }

    // MARK: Presentation

    func present(_ next: Presented?) {
        guard presented != nil, next != nil else { presented = next; return }
        presented = nil
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(450))
            self.presented = next
        }
    }

    func openSwitcher() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        present(.switcher)
    }

    // MARK: Switching (FR-20...FR-24)

    func switchTo(_ id: UUID, announce: Bool = true) {
        guard let target = store.account(id: id) else { return }
        let changed = activeId != id
        store.setActive(id)
        activeId = id
        web.touch(id)
        syncFromStore()
        if changed {
            Log.pool.info("switched to \(id.uuidString.prefix(8), privacy: .public)")
            if announce {
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                toast = Toast(text: "Sekarang: \(target.label)", colorIndex: target.colorIndex)
            }
        }
        Task { await checkSession(id) }
    }

    func switchNeighbor(_ direction: Int) {
        guard let id = activeId, let next = store.neighbor(of: id, direction: direction) else { return }
        switchTo(next.id)
    }

    // MARK: Accounts (FR-01...FR-06)

    @discardableResult
    func addAccount(label: String, colorIndex: Int?, demo: Bool) throws -> Account {
        let account = try store.add(label: label, colorIndex: colorIndex, source: demo ? .demo : .web, demo: demo)
        syncFromStore()
        if demo || activeId == nil { switchTo(account.id, announce: false) }
        return account
    }

    func addDemo() {
        var n = 1
        while (try? store.add(label: n == 1 ? "Demo" : "Demo \(n)", demo: true)) == nil && n < 20 { n += 1 }
        syncFromStore()
        if let demo = accounts.last(where: { $0.demo }) { switchTo(demo.id) }
    }

    func rename(_ id: UUID, to label: String) throws {
        let trimmed = label.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { throw PoolError.emptyLabel }
        if accounts.contains(where: { $0.id != id && $0.label.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            throw PoolError.duplicateLabel(trimmed)
        }
        store.modify(id: id) { $0.label = trimmed }
        syncFromStore()
    }

    func setColor(_ id: UUID, index: Int) {
        store.modify(id: id) { $0.colorIndex = index }
        syncFromStore()
    }

    /// Fase 3: lower number = preferred in Merge/priority mode.
    func setPriority(_ id: UUID, _ priority: Int) {
        store.modify(id: id) { $0.priority = max(0, min(priority, 9)) }
        syncFromStore()
    }

    func setEnabled(_ id: UUID, _ enabled: Bool) {
        store.modify(id: id) { $0.enabled = enabled }
        if !enabled, activeId == id, let next = store.neighbor(of: id, direction: 1) {
            switchTo(next.id)
        }
        syncFromStore()
    }

    func move(fromOffsets: IndexSet, toOffset: Int) {
        store.move(fromOffsets: fromOffsets, toOffset: toOffset)
        syncFromStore()
    }

    /// FR-03 / FR-32: evict web view, remove the WebKit data store, Keychain item, then the record.
    func deleteAccount(_ id: UUID) async {
        guard let account = store.account(id: id) else { return }
        web.evict(id)
        web.dropStore(id)
        if !account.demo {
            do {
                try await WKWebsiteDataStore.remove(forIdentifier: id)
            } catch {
                Log.web.error("data store removal failed: \(String(describing: error), privacy: .public)")
            }
        }
        Keychain.deleteCookieHeader(accountId: id)
        await chat.forgetAccount(id)
        let next = store.remove(id: id)
        if activeId == id {
            activeId = next?.id ?? store.accountOnLaunch()?.id
            if let id = activeId { store.setActive(id) }
        }
        syncFromStore()
        toast = Toast(text: "Akun \(account.label) dihapus", colorIndex: nil)
        Log.pool.info("deleted \(id.uuidString.prefix(8), privacy: .public)")
    }

    /// FR-04: clear the login but keep the account.
    func logout(_ id: UUID) async {
        guard let account = store.account(id: id), !account.demo else { return }
        let dataStore = web.dataStore(for: account)
        await HatchCookies.removeMuseCookies(in: dataStore)
        await dataStore.removeData(ofTypes: WKWebsiteDataStore.allWebsiteDataTypes(), modifiedSince: .distantPast)
        Keychain.deleteCookieHeader(accountId: id)
        await chat.factory.drop(id)
        store.modify(id: id) {
            $0.state = .authNeeded
            $0.sessionExpiresAt = nil
            $0.lastError = ""
        }
        syncFromStore()
        web.peek(id)?.load(URLRequest(url: WebViewFactory.museHome))
        toast = Toast(text: "\(account.label) keluar", colorIndex: account.colorIndex)
    }

    // MARK: Sessions (FR-40...FR-43)

    func checkSession(_ id: UUID) async {
        guard let account = store.account(id: id), !account.demo, !checking.contains(id) else { return }
        checking.insert(id)
        defer { checking.remove(id) }

        let dataStore = web.dataStore(for: account)
        var cookie = await HatchCookies.hatchSess(in: dataStore)
        if cookie == nil,
           let header = Keychain.readCookieHeader(accountId: id),
           let records = try? CookieParser.parse(header) {
            await HatchCookies.set(records, in: dataStore)
            cookie = await HatchCookies.hatchSess(in: dataStore)
            Log.pool.info("restored cookies from keychain for \(id.uuidString.prefix(8), privacy: .public)")
        }

        let verdict = SessionCheck.evaluate(hatchSessValue: cookie?.value, expires: cookie?.expiresDate)
        if verdict.state == .online {
            let all = await HatchCookies.museCookies(in: dataStore)
            do { try Keychain.saveCookieHeader(HatchCookies.headerValue(all), accountId: id) } catch {
                Log.security.error("keychain save failed: \(String(describing: error), privacy: .public)")
            }
        } else {
            Keychain.deleteCookieHeader(accountId: id)
        }

        store.modify(id: id) { a in
            a.sessionExpiresAt = verdict.expiresAt
            if verdict.state == .online {
                if a.state != .cooldown { a.state = .online }
                a.lastError = ""
            } else if cookie == nil && a.state == .new {
                a.lastError = "" // never logged in yet: keep `new`
            } else {
                a.state = .authNeeded
                a.lastError = cookie == nil ? "Sesi tidak ditemukan" : "Sesi kedaluwarsa"
            }
        }
        syncFromStore()
    }

    func checkAllSessions() async {
        for account in accounts where !account.demo {
            await checkSession(account.id)
        }
    }

    /// Runs while the root view is alive: FR-41's 15-minute check.
    func periodicSessionChecks() async {
        while !Task.isCancelled {
            try? await Task.sleep(for: .seconds(15 * 60))
            await checkAllSessions()
        }
    }

    /// FR-12: paste cookies into the account's data store.
    func importCookies(_ text: String, into id: UUID) async throws {
        guard let account = store.account(id: id), !account.demo else { return }
        let records = try CookieParser.parse(text)
        let dataStore = web.dataStore(for: account)
        await HatchCookies.set(records, in: dataStore)
        store.modify(id: id) { $0.source = .paste }
        await checkSession(id)
        web.peek(id)?.load(URLRequest(url: WebViewFactory.museHome))
        if let updated = account(id), updated.state == .online {
            toast = Toast(text: "Cookie \(updated.label) terpasang", colorIndex: updated.colorIndex)
        }
    }

    /// Called by the login screen once `hatch_sess` appears.
    func loginSucceeded(_ id: UUID) async {
        store.modify(id: id) { if $0.source != .paste { $0.source = .web } }
        await checkSession(id)
        web.peek(id)?.load(URLRequest(url: WebViewFactory.museHome))
        switchTo(id, announce: false)
        if let a = account(id) {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            toast = Toast(text: "Login \(a.label) berhasil", colorIndex: a.colorIndex)
        }
    }

    private func navigationFailed(_ id: UUID, _ error: Error) {
        let ns = error as NSError
        let offlineCodes = [NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
                            NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost, NSURLErrorTimedOut,
                            NSURLErrorDNSLookupFailed]
        guard ns.domain == NSURLErrorDomain, offlineCodes.contains(ns.code) else { return }
        store.modify(id: id) { a in
            if a.state == .online || a.state == .new { a.state = .offline }
            a.lastError = "Tidak ada koneksi"
        }
        syncFromStore()
    }

    // MARK: Turns (Fase 2/3)

    /// Applies what a turn learned about the accounts: state, cooldown, counters, VM id.
    func applyOutcomes(_ outcomes: [AccountOutcome]) {
        for o in outcomes {
            store.modify(id: o.accountId) { a in
                a.state = o.state
                a.lastError = o.lastError ?? ""
                a.cooldownUntil = o.cooldownUntil
                a.turns += o.turnDelta
                a.errors += o.errorDelta
                if let vm = o.vmId, !vm.isEmpty { a.vmId = vm }
                if o.turnDelta > 0 { a.lastUsedAt = Date() }
            }
            if o.state == .authNeeded { Keychain.deleteCookieHeader(accountId: o.accountId) }
        }
        syncFromStore()
    }

    func markAuthNeeded(_ id: UUID, reason: String) {
        store.modify(id: id) { a in
            a.state = .authNeeded
            a.lastError = Redaction.redact(reason)
            a.cooldownUntil = Date().addingTimeInterval(Cooldown.seconds(for: .auth))
        }
        syncFromStore()
    }

    /// Fase 3: one account from a Muara export bundle. Cookies go to the Keychain and the web data store.
    func importAccount(_ exported: ExportAccount) async throws {
        let records = try CookieParser.parse(exported.cookieHeader)
        let account = try store.add(label: exported.label, colorIndex: nil, source: .muara, demo: false)
        store.modify(id: account.id) { a in
            a.priority = exported.priority
            a.enabled = exported.enabled
            a.vmId = exported.vmId ?? ""
        }
        try Keychain.saveCookieHeader(CookieParser.headerValue(records), accountId: account.id)
        await HatchCookies.set(records, in: web.dataStore(for: account))
        syncFromStore()
        await checkSession(account.id)
        if activeId == nil { switchTo(account.id, announce: false) }
    }

    /// Widget links (`musepool://…`) and App Intents land here.
    func handle(_ action: WidgetSnapshot.Action) {
        switch action {
        case .switchTo(let id): if store.account(id: id) != nil { switchTo(id) }
        case .next: switchNeighbor(1)
        case .approvals: present(.approvals)
        }
    }

    func handle(url: URL) {
        if let action = WidgetSnapshot.action(for: url) { handle(action) }
    }

    func applyPendingAction() {
        if let action = PendingAction.take() { handle(action) }
    }

    // MARK: Lifecycle

    func sceneDidBecomeActive() {
        if settings.appLockEnabled, let t = backgroundedAt,
           Date().timeIntervalSince(t) >= Double(settings.autoLockMinutes) * 60 {
            isLocked = true
        }
        backgroundedAt = nil
        applyPendingAction()
        Task { await checkAllSessions() }
    }

    func sceneDidEnterBackground() {
        backgroundedAt = Date()
        if settings.appLockEnabled && settings.autoLockMinutes == 0 { isLocked = true }
    }

    func didReceiveMemoryWarning() {
        Log.web.notice("memory warning: evicting inactive web views")
        web.evictAll(except: activeId)
    }

    func unlock() async {
        if await AppLock.authenticate(reason: "Buka MusePool") { isLocked = false }
    }

    // MARK: Diagnostics (FR-72)

    func diagnosticsText() -> String {
        let version = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?")
            + " (" + (Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?") + ")"
        let device = UIDevice.current
        return Diagnostics.report(accounts: accounts, settings: settings, appVersion: version,
                                  system: "\(device.systemName) \(device.systemVersion) \(device.model)",
                                  warmAccountIds: web.warmIds)
    }
}
