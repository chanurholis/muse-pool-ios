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
                            Label("Delete", systemImage: "trash")
                        }
                        if !account.demo && account.displayState().needsLogin {
                            Button {
                                model.present(.login(account))
                            } label: {
                                Label("Log in", systemImage: "person.badge.key")
                            }
                            .tint(.blue)
                        }
                    }
                    .swipeActions(edge: .leading) {
                        if account.id != model.activeId && account.enabled {
                            Button {
                                model.switchTo(account.id)
                            } label: {
                                Label("Activate", systemImage: "arrow.right.circle")
                            }
                            .tint(.green)
                        }
                    }
                }
                .onMove { from, to in
                    model.move(fromOffsets: from, toOffset: to)
                }
            } header: {
                Text("\(model.accounts.count) of \(PoolStore.maxAccounts) accounts")
            } footer: {
                Text("Touch and hold, then drag to reorder. This order is used by the switcher and when swiping the header.")
            }
        }
        .navigationTitle("Accounts")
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
                .accessibilityLabel("Add account")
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
                        Text("disabled").font(.caption2).foregroundStyle(.secondary)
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
            account.map { "Delete account \"\($0.label)\"?" } ?? "",
            isPresented: Binding(get: { account != nil }, set: { if !$0 { account = nil } }),
            titleVisibility: .visible,
            presenting: account
        ) { a in
            Button("Delete \(a.label)", role: .destructive) {
                Task {
                    await model.deleteAccount(a.id)
                    onDeleted()
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This account's login, cookies and local data are removed from this device. The muse.ai account itself is unchanged.")
        }
    }
}

extension View {
    func deleteAccountDialog(account: Binding<Account?>, onDeleted: @escaping () -> Void = {}) -> some View {
        modifier(DeleteAccountDialog(account: account, onDeleted: onDeleted))
    }
}
