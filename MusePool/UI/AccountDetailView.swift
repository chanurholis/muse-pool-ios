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
                        LabeledContent("Sesi", value: SessionCheck.expiryText(account.sessionExpiresAt))
                    }
                    LabeledContent("Sumber", value: sourceText(account.source))
                    if let used = account.lastUsedAt {
                        LabeledContent("Terakhir dipakai") {
                            Text(used, format: .relative(presentation: .named))
                        }
                    }
                    if !account.lastError.isEmpty {
                        LabeledContent("Catatan", value: account.lastError)
                    }
                    if !account.vmId.isEmpty {
                        LabeledContent("VM", value: String(account.vmId.prefix(4)) + "…")
                    }
                }

                Section {
                    Toggle("Tampil di switcher", isOn: Binding(
                        get: { account.enabled },
                        set: { model.setEnabled(account.id, $0) }))
                    if account.id != model.activeId && account.enabled {
                        Button("Jadikan akun aktif") { model.switchTo(account.id) }
                    }
                    Stepper("Prioritas Gabung: \(account.priority)", value: Binding(
                        get: { account.priority },
                        set: { model.setPriority(account.id, $0) }), in: 0...9)
                    if account.turns > 0 || account.errors > 0 {
                        LabeledContent("Giliran / gagal", value: "\(account.turns) / \(account.errors)")
                    }
                }

                if !account.demo {
                    Section("Login") {
                        Button(account.displayState().needsLogin ? "Login di muse.ai" : "Login ulang") {
                            model.present(.login(account))
                        }
                        Button("Tempel cookie…") { model.present(.paste(account)) }
                        Button("Periksa sesi sekarang") {
                            Task { await model.checkSession(account.id) }
                        }
                        if account.displayState() == .online {
                            Button("Keluar (logout)", role: .destructive) { confirmLogout = true }
                        }
                    }
                }

                Section {
                    Button("Hapus akun…", role: .destructive) { pendingDelete = account }
                }
            }
            .navigationTitle(account.label)
            .navigationBarTitleDisplayMode(.inline)
            .onAppear { label = account.label }
            .onChange(of: account.label) { _, newValue in label = newValue }
            .onDisappear {
                if model.account(accountId) != nil, label != account.label { commitLabel(account) }
            }
            .confirmationDialog("Keluar dari \(account.label)?", isPresented: $confirmLogout, titleVisibility: .visible) {
                Button("Keluar", role: .destructive) {
                    Task { await model.logout(account.id) }
                }
            } message: {
                Text("Cookie dan data situs akun ini dihapus dari iPhone. Akun tetap ada di daftar dan bisa login lagi.")
            }
            .deleteAccountDialog(account: $pendingDelete) { dismiss() }
            .alert("Tidak bisa disimpan",
                   isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        } else {
            ContentUnavailableView("Akun sudah dihapus", systemImage: "trash")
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
        case .web: return "Login di aplikasi"
        case .paste: return "Tempel cookie"
        case .demo: return "Demo (offline)"
        case .muara: return "Impor dari Muara"
        }
    }
}
