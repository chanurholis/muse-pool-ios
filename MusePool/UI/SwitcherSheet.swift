import SwiftUI
import MusePoolCore

/// The quick switcher (FR-20): one tap on a row switches and closes the sheet.
struct SwitcherSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.switchable) { account in
                        let isActive = account.id == model.activeId
                        Button {
                            model.switchTo(account.id)
                            dismiss()
                        } label: {
                            SwitcherRow(account: account, isActive: isActive)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Akun \(account.label), \(account.displayState().label)\(isActive ? ", aktif" : "")")
                        .accessibilityHint("Ketuk dua kali untuk pindah")
                    }
                } footer: {
                    let hidden = model.accounts.count - model.switchable.count
                    if hidden > 0 {
                        Text("\(hidden) akun nonaktif tidak ditampilkan. Aktifkan lagi lewat Kelola akun.")
                    }
                }
                Section {
                    Button {
                        model.present(.add)
                    } label: {
                        Label("Tambah akun…", systemImage: "plus.circle")
                    }
                    .disabled(model.accounts.count >= PoolStore.maxAccounts)
                    NavigationLink {
                        AccountsView()
                    } label: {
                        Label("Kelola akun", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .navigationTitle("Pindah akun")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Tutup") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }
}

struct SwitcherRow: View {
    let account: Account
    let isActive: Bool

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(account: account, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(account.label).font(.body.weight(isActive ? .semibold : .regular))
                StatusBadge(state: account.displayState(), detail: detailText)
            }
            Spacer()
            if isActive {
                Image(systemName: "checkmark")
                    .fontWeight(.semibold)
                    .foregroundStyle(.tint)
            }
        }
        .contentShape(Rectangle())
        .padding(.vertical, 4)
    }

    private var detailText: String? {
        if account.displayState() == .cooldown, let until = account.cooldownUntil {
            return "cooldown, " + SessionCheck.expiryText(until)
        }
        return nil
    }
}
