import AppIntents
import Foundation
import MusePoolCore

/// Accounts as Shortcuts sees them (labels only).
struct AccountEntity: AppEntity, Identifiable {
    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "MusePool account")
    static var defaultQuery = AccountQuery()

    var id: UUID
    var label: String

    var displayRepresentation: DisplayRepresentation { DisplayRepresentation(title: "\(label)") }

    static func all() -> [AccountEntity] {
        guard let snap = WidgetStore.read() else { return [] }
        return snap.rows.map { AccountEntity(id: $0.id, label: $0.label) }
    }
}

struct AccountQuery: EntityQuery {
    func entities(for identifiers: [UUID]) async throws -> [AccountEntity] {
        AccountEntity.all().filter { identifiers.contains($0.id) }
    }
    func suggestedEntities() async throws -> [AccountEntity] { AccountEntity.all() }
}

/// "Switch MusePool to <account>" from Shortcuts, Siri or the Action button. Opens the app on that account.
struct SwitchAccountIntent: AppIntent {
    static var title: LocalizedStringResource = "Switch MusePool account"
    static var description = IntentDescription("Opens MusePool on the chosen muse.ai account.")
    static var openAppWhenRun: Bool = true

    @Parameter(title: "Account")
    var account: AccountEntity

    static var parameterSummary: some ParameterSummary {
        Summary("Switch to \(\.$account)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingAction.set(.switchTo(account.id))
        return .result()
    }
}

/// "Next MusePool account" for a one-tap toggle.
struct NextAccountIntent: AppIntent {
    static var title: LocalizedStringResource = "Next MusePool account"
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        PendingAction.set(.next)
        return .result()
    }
}

struct MusePoolShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NextAccountIntent(), phrases: ["Next account in \(.applicationName)", "Switch \(.applicationName) account"],
                    shortTitle: "Next account", systemImageName: "arrow.triangle.2.circlepath")
        AppShortcut(intent: SwitchAccountIntent(), phrases: ["Switch \(.applicationName) to \(\.$account)"],
                    shortTitle: "Switch account", systemImageName: "person.2")
    }
}

/// An action requested from outside the UI (intent, widget link) that the app applies when it is active.
enum PendingAction {
    static let key = "pendingAction"

    static func set(_ action: WidgetSnapshot.Action) {
        let value: String
        switch action {
        case .switchTo(let id): value = "switch:\(id.uuidString)"
        case .next: value = "next"
        case .approvals: value = "approvals"
        }
        WidgetStore.defaults?.set(value, forKey: key)
        NotificationCenter.default.post(name: .musePoolPendingAction, object: nil)
    }

    static func take() -> WidgetSnapshot.Action? {
        guard let d = WidgetStore.defaults, let v = d.string(forKey: key) else { return nil }
        d.removeObject(forKey: key)
        if v == "next" { return .next }
        if v == "approvals" { return .approvals }
        if v.hasPrefix("switch:"), let id = UUID(uuidString: String(v.dropFirst(7))) { return .switchTo(id) }
        return nil
    }
}

extension Notification.Name {
    static let musePoolPendingAction = Notification.Name("id.musepool.pendingAction")
}

/// Shared container (App Group) for the widget snapshot and pending actions. Falls back to the app's own
/// container when the group entitlement is missing, so the app keeps working without the widget.
enum WidgetStore {
    static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetSnapshot.appGroup) ?? .standard }

    static var fileURL: URL? {
        let base = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: WidgetSnapshot.appGroup)
            ?? FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        return base?.appendingPathComponent(WidgetSnapshot.fileName)
    }

    static func write(_ snap: WidgetSnapshot) {
        guard let url = fileURL, let data = try? snap.encoded() else { return }
        try? data.write(to: url, options: [.atomic])
    }

    static func read() -> WidgetSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return try? WidgetSnapshot.decode(data)
    }
}
