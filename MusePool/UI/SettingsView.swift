import SwiftUI
import MusePoolCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker("Mode", selection: $model.settings.mode) {
                    Text("Switch (one active account)").tag(PoolMode.switchMode)
                    Text("Merge (automatic)").tag(PoolMode.merge)
                }
                if model.settings.mode == .merge {
                    Picker("Strategy", selection: $model.settings.strategy) {
                        Text("Priority").tag(PoolStrategy.priority)
                        Text("Round robin").tag(PoolStrategy.roundRobin)
                    }
                }
                Toggle("Native chat (no web view)", isOn: $model.settings.nativeChat)
                if model.settings.nativeChat {
                    Toggle("Confirm before handing over context", isOn: $model.settings.confirmHandoff)
                }
            } header: {
                Text("Pool")
            } footer: {
                Text(model.settings.nativeChat
                     ? "Native chat talks to the muse.ai gateway directly (unofficial protocol, may change). Merge mode and failover apply to native chat only; account priorities are set in the account detail."
                     : "Web chat shows the real muse.ai per account. Turn on native chat for Merge mode, automatic failover and cross-account approvals.")
            }

            Section("On launch") {
                Picker("Account on launch", selection: $model.settings.openWithAccountId) {
                    Text("Last used account").tag(UUID?.none)
                    ForEach(model.accounts) { a in
                        Text(a.label).tag(Optional(a.id))
                    }
                }
            }

            Section {
                Stepper("Accounts kept ready: \(model.settings.warmLimit)",
                        value: $model.settings.warmLimit, in: PoolSettings.warmLimitRange)
            } header: {
                Text("Performance")
            } footer: {
                Text("How many accounts stay loaded in memory so switching is instant. More means more memory; when memory runs low, inactive accounts are released automatically.")
            }

            Section("Security") {
                Toggle("Lock with Face ID / passcode", isOn: $model.settings.appLockEnabled)
                    .disabled(!AppLock.canLock)
                if model.settings.appLockEnabled {
                    Picker("Lock again after", selection: $model.settings.autoLockMinutes) {
                        ForEach(PoolSettings.autoLockChoices, id: \.self) { m in
                            Text(m == 0 ? "Immediately" : "\(m) min").tag(m)
                        }
                    }
                }
                if !AppLock.canLock {
                    Text("Set a device passcode first to use the lock.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Sessions") {
                Button("Check all sessions now") {
                    Task { await model.checkAllSessions() }
                }
            }

            Section {
                Button("Import from Muara…", systemImage: "square.and.arrow.down") { model.present(.importBundle) }
                Button("Approvals", systemImage: "hand.raised") { model.present(.approvals) }
            } header: {
                Text("Pool across devices")
            } footer: {
                Text("Export accounts from Muara on the Mac with scripts/export-from-muara.sh, then import them here with the bundle passphrase. Shortcuts: \"Switch MusePool account\" and \"Next MusePool account\" are available in the Shortcuts app and for the Action button; the Home Screen widget shows the active account.")
            }

            Section {
                Button(copied ? "Copied" : "Copy diagnostics") {
                    UIPasteboard.general.string = model.diagnosticsText()
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                }
            } header: {
                Text("Diagnostics")
            } footer: {
                Text("A summary of account states without cookie or token values.")
            }

            Section("About") {
                LabeledContent("Version", value: versionText)
                LabeledContent("Accounts", value: "\(model.accounts.count) of \(PoolStore.maxAccounts)")
                LabeledContent("Accounts ready now", value: "\(model.web.warmIds.count)")
            }
        }
        .navigationTitle("Settings")
    }

    private var versionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
