import SwiftUI
import MusePoolCore

struct AccountDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let accountId: UUID

    @State private var label = ""
    @State private var pendingDelete: Account?
    @State private var confirmLogout = false
    @State private var errorMessage: String?

    var body: some View {
        if let account = model.account(accountId) {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(account: account, size: 56)
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Label", text: $label)
                                .font(.title3.weight(.semibold))
                                .submitLabel(.done)
                                .onSubmit { commitLabel(account) }
                            StatusBadge(state: account.displayState())
                        }
                    }
                    .padding(.vertical, 4)
                    ColorPickerRow(selected: account.colorIndex) { model.setColor(account.id, index: $0) }
                }

                Section("Status") {
                    LabeledContent("Status", value: account.displayState().label)
                    if !account.demo {
                        LabeledContent("Session", value: SessionCheck.expiryText(account.sessionExpiresAt))
                    }
                    LabeledContent("Source", value: sourceText(account.source))
                    if let used = account.lastUsedAt {
                        LabeledContent("Last used") {
                            Text(used, format: .relative(presentation: .named))
                        }
                    }
                    if !account.lastError.isEmpty {
                        LabeledContent("Note", value: account.lastError)
                    }
                    if !account.vmId.isEmpty {
                        LabeledContent("VM", value: String(account.vmId.prefix(4)) + "…")
                    }
                }

                Section {
                    Toggle("Show in switcher", isOn: Binding(
                        get: { account.enabled },
                        set: { model.setEnabled(account.id, $0) }))
                    if account.id != model.activeId && account.enabled {
                        Button("Make active") { model.switchTo(account.id) }
                    }
                    Stepper("Merge priority: \(account.priority)", value: Binding(
                        get: { account.priority },
                        set: { model.setPriority(account.id, $0) }), in: 0...9)
                    if account.turns > 0 || account.errors > 0 {
                        LabeledContent("Turns / failures", value: "\(account.turns) / \(account.errors)")
                    }
                }

                if !account.demo {
                    Section("Login") {
                        Button(account.displayState().needsLogin ? "Log in at muse.ai" : "Log in again") {
                            model.present(.login(account))
                        }
                        Button("Paste cookies…") { model.present(.paste(account)) }
                        Button("Check session now") {
                            Task { await model.checkSession(account.id) }
                        }
                        if account.displayState() == .online {
                            Button("Log out", role: .destructive) { confirmLogout = true }
                        }
                    }
                }

                Section {
                    Button("Delete account…", role: .destructive) { pendingDelete = account }
                }
            }
            .navigationTitle(account.label)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { label = account.label }
            .onChange(of: account.label) { _, newValue in label = newValue }
            .onDisappear {
                if model.account(accountId) != nil, label != account.label { commitLabel(account) }
            }
            .confirmationDialog("Log out of \(account.label)?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Log out", role: .destructive) {
                    Task { await model.logout(account.id) }
                }
            } message: {
                Text("This account's cookies and site data are removed from this device. The account stays in the list and can log in again.")
            }
            .deleteAccountDialog(account: $pendingDelete) { dismiss() }
            .alert("Cannot save",
                   isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        } else {
            ContentUnavailableView("Account deleted", systemImage: "trash")
        }
    }

    private func commitLabel(_ account: Account) {
        guard label != account.label else { return }
        do {
            try model.rename(account.id, to: label)
        } catch {
            errorMessage = error.localizedDescription
            label = account.label
        }
    }

    private func sourceText(_ source: AccountSource) -> String {
        switch source {
        case .web: return "In-app login"
        case .paste: return "Pasted cookies"
        case .demo: return "Demo (offline)"
        case .muara: return "Imported from Muara"
        }
    }
}
