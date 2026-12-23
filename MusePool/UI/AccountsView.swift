import SwiftUI
import MusePoolCore

/// Account list (FR-02): reorder, swipe to activate / login / delete.
struct AccountsView: View {
    @Environment(AppModel.self) private var model
    @State private var pendingDelete: Account?

    var body: some View {
        List {
            Section {
                ForEach(model.accounts) { account in
                    NavigationLink(value: account.id) {
                        AccountRow(account: account, isActive: account.id == model.activeId)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button(role: .destructive) {
                            pendingDelete = account
                        } label: {
                            Label("Hapus", systemImage: "trash")
                        }
                        if !account.demo && account.displayState().needsLogin {
                            Button {
                                model.present(.login(account))
                            } label: {
                                Label("Login", systemImage: "person.badge.key")
                            }
                            .tint(.blue)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if account.id != model.activeId && account.enabled {
                            Button {
                                model.switchTo(account.id)
                            } label: {
                                Label("Aktifkan", systemImage: "arrow.right.circle")
                            }
                            .tint(.green)
                        }
                    }
                }
                .onMove { from, to in
                    model.move(fromOffsets: from, toOffset: to)
                }
            } header: {
                Text("\(model.accounts.count) dari \(PoolStore.maxAccounts) akun")
            } footer: {
                Text("Tahan lalu geser untuk mengubah urutan. Urutan ini dipakai di switcher dan saat menggeser header.")
            }
        }
        .navigationTitle("Akun")
        .navigationDestination(for: UUID.self) { id in
            AccountDetailView(accountId: id)
        }
        .toolbar {
            ToolbarItem(placement: .topBarLeading) { EditButton() }
            ToolbarItem(placement: .primaryAction) {
                Button {
                    model.present(.add)
                } label: {
                    Image(systemName: "plus")
                }
                .disabled(model.accounts.count >= PoolStore.maxAccounts)
                .accessibilityLabel("Tambah akun")
            }
        }
        .deleteAccountDialog(account: $pendingDelete)
    }
}

struct AccountRow: View {
    let account: Account
    let isActive: Bool

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(account: account, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(account.label).font(.body.weight(isActive ? .semibold : .regular))
                    if account.demo {
                        Text("demo").font(.caption2).padding(.horizontal, 6).padding(.vertical, 2)
                            .background(Color.secondary.opacity(0.15), in: Capsule())
                    }
                    if !account.enabled {
                        Text("nonaktif").font(.caption2).foregroundStyle(.secondary)
                    }
                }
                HStack(spacing: 8) {
                    StatusBadge(state: account.displayState())
                    if let used = account.lastUsedAt {
                        Text(used, format: .relative(presentation: .named))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer()
            if isActive {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
            }
        }
        .padding(.vertical, 2)
    }
}

/// Named destructive confirmation (FR-03). Deletion runs through `AppModel.deleteAccount`.
struct DeleteAccountDialog: ViewModifier {
    @Environment(AppModel.self) private var model
    @Binding var account: Account?
    var onDeleted: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            account.map { "Hapus akun \"\($0.label)\"?" } ?? "",
            isPresented: Binding(get: { account != nil }, set: { if !$0 { account = nil } }),
            titleVisibility: .visible,
            presenting: account
        ) { a in
            Button("Hapus \(a.label)", role: .destructive) {
                Task {
                    await model.deleteAccount(a.id)
                    onDeleted()
                }
            }
            Button("Batal", role: .cancel) {}
        } message: { _ in
            Text("Login, cookie, dan data lokal akun ini dihapus dari iPhone. Akun di muse.ai sendiri tidak berubah.")
        }
    }
}

extension View {
    func deleteAccountDialog(account: Binding<Account?>, onDeleted: @escaping () -> Void = {}) -> some View {
        modifier(DeleteAccountDialog(account: account, onDeleted: onDeleted))
    }
}
