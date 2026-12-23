import SwiftUI
import MusePoolCore

/// Sentinel approvals of every online account in one list (FR-54).
struct ApprovalsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var deciding: String?

    var body: some View {
        NavigationStack {
            List {
                if model.chat.approvals.isEmpty {
                    ContentUnavailableView("No approvals", systemImage: "checkmark.shield",
                                           description: Text("Permission requests from Muse (for example sending an email or accessing a site) appear here for all accounts."))
                        .listRowBackground(Color.clear)
                }
                ForEach(model.chat.approvals) { ap in
                    ApprovalCard(approval: ap, deciding: deciding == ap.id) { option in
                        deciding = ap.id
                        Task {
                            await model.chat.decide(ap, option: option)
                            deciding = nil
                        }
                    }
                }
                if let err = model.chat.approvalsError {
                    Section { Text(err).font(.footnote).foregroundStyle(.secondary) }
                }
            }
            .navigationTitle("Approvals")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { Task { await model.chat.refreshApprovals() } } label: { Image(systemName: "arrow.clockwise") }
                }
            }
            .refreshable { await model.chat.refreshApprovals() }
        }
    }
}

struct ApprovalCard: View {
    @Environment(AppModel.self) private var model
    let approval: Approval
    let deciding: Bool
    let onDecide: (ApprovalOption) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                if let id = approval.accountId, let a = model.account(id) {
                    AvatarView(account: a, size: 24, showStatus: false)
                    Text(a.label).font(.caption.weight(.semibold)).foregroundStyle(AccountPalette.color(a.colorIndex))
                }
                Spacer()
                if let exp = approval.expiresAtMs {
                    Text(Date(timeIntervalSince1970: Double(exp) / 1000), style: .relative)
                        .font(.caption2).foregroundStyle(.secondary)
                }
            }
            Text(approval.title).font(.headline)
            if let s = approval.summary, s != approval.title {
                Text(s).font(.subheadline).foregroundStyle(.secondary)
            }
            ForEach(Array(approval.detailRows.enumerated()), id: \.offset) { _, row in
                LabeledContent(row.label, value: row.value).font(.caption)
            }
            HStack {
                ForEach(Array(approval.options.enumerated()), id: \.offset) { _, opt in
                    Button(opt.label.capitalized) { onDecide(opt) }
                        .buttonStyle(.bordered)
                        .tint(opt.kind.hasPrefix("deny") ? .red : (opt.kind.hasPrefix("allow") ? .green : .accentColor))
                        .controlSize(.small)
                }
                if deciding { ProgressView().controlSize(.small) }
            }
        }
        .padding(.vertical, 4)
    }
}
