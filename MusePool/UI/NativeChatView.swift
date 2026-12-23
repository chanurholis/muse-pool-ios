import SwiftUI
import MusePoolCore

/// Fase 2: the pool's own chat. Threads on the left-hand list, one conversation at a time.
struct NativeChatView: View {
    @Environment(AppModel.self) private var model
    @State private var path: [UUID] = []

    private var pendingHandoff: Binding<ChatModel.PendingHandoff?> {
        Binding(get: { model.chat.pendingHandoff }, set: { model.chat.pendingHandoff = $0 })
    }

    var body: some View {
        NavigationStack(path: $path) {
            ThreadListView(onOpen: { id in path = [id] })
                .navigationDestination(for: UUID.self) { id in
                    ConversationView(threadId: id)
                }
        }
        .task { await model.chat.approvalsLoop() }
        .onAppear {
            if path.isEmpty, let id = model.chat.selectedThreadId, model.chat.threads.count == 1 { path = [id] }
        }
        .alert(item: pendingHandoff) { p in
            let target = model.account(p.toAccountId)?.label ?? "akun lain"
            return Alert(title: Text("Lanjutkan di \(target)?"),
                         message: Text("Percakapan ini terakhir dijawab akun lain. \(p.lines) pesan terakhir akan dikirim sebagai konteks ke \(target) supaya jawabannya nyambung."),
                         primaryButton: .default(Text("Kirim dengan konteks")) { model.chat.confirmPendingHandoff() },
                         secondaryButton: .cancel(Text("Batal")))
        }
    }
}

struct ThreadListView: View {
    @Environment(AppModel.self) private var model
    var onOpen: (UUID) -> Void

    var body: some View {
        List {
            if !model.chat.approvals.isEmpty {
                Section {
                    Button {
                        model.present(.approvals)
                    } label: {
                        Label("\(model.chat.approvals.count) persetujuan menunggu", systemImage: "hand.raised.fill")
                            .foregroundStyle(.orange)
                    }
                }
            }
            Section {
                if model.chat.threads.isEmpty {
                    ContentUnavailableView("Belum ada percakapan", systemImage: "bubble.left.and.bubble.right",
                                           description: Text("Mulai percakapan baru. Jawaban datang dari akun aktif, atau dari akun terbaik dalam mode Gabung."))
                        .listRowBackground(Color.clear)
                }
                ForEach(model.chat.threads) { t in
                    Button { onOpen(t.id) } label: {
                        ThreadRow(thread: t)
                    }
                    .tint(.primary)
                }
                .onDelete { idx in
                    for i in idx { model.chat.delete(model.chat.threads[i].id) }
                }
            } footer: {
                Text(model.settings.mode == .merge
                     ? "Mode Gabung: setiap pesan dijawab akun yang tersedia (\(model.settings.strategy == .priority ? "prioritas" : "bergilir")), gagal sebelum terkirim otomatis dialihkan."
                     : "Mode Pindah: pesan dijawab akun aktif (\(model.activeAccount?.label ?? "-")). Ganti akun lewat header.")
            }
        }
        .navigationTitle("Chat")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    let t = model.chat.newThread()
                    onOpen(t.id)
                } label: { Image(systemName: "square.and.pencil") }
                .accessibilityLabel("Percakapan baru")
            }
        }
    }
}

struct ThreadRow: View {
    @Environment(AppModel.self) private var model
    let thread: PoolThread

    var body: some View {
        HStack(spacing: 12) {
            if let id = thread.lastAccountId, let a = model.account(id) {
                AvatarView(account: a, size: 32, showStatus: false)
            } else {
                Circle().fill(Color.secondary.opacity(0.2)).frame(width: 32, height: 32)
                    .overlay { Image(systemName: "bubble.left").font(.caption).foregroundStyle(.secondary) }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(thread.title).font(.body.weight(.medium)).lineLimit(1)
                Text(thread.preview.isEmpty ? "Belum ada pesan" : thread.preview)
                    .font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer()
            Text(thread.updatedAt, style: .relative).font(.caption2).foregroundStyle(.tertiary)
        }
        .padding(.vertical, 2)
    }
}

struct ConversationView: View {
    @Environment(AppModel.self) private var model
    let threadId: UUID
    @State private var text = ""
    @State private var renaming = false
    @State private var newTitle = ""
    @FocusState private var focused: Bool

    private var thread: PoolThread? { model.chat.threads.first { $0.id == threadId } }
    private var busy: Bool { model.chat.busyThreadId == threadId }

    var body: some View {
        VStack(spacing: 0) {
            if let thread = thread {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(spacing: 10) {
                            ForEach(thread.messages) { m in
                                MessageBubble(message: m)
                            }
                            if busy {
                                ThinkingRow(events: model.chat.liveEvents, draft: model.chat.draftText)
                                    .id("thinking")
                            }
                            Color.clear.frame(height: 1).id("bottom")
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 8)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onChange(of: thread.messages.count) { _, _ in
                        withAnimation { proxy.scrollTo("bottom", anchor: .bottom) }
                    }
                    .onChange(of: model.chat.draftText) { _, _ in proxy.scrollTo("bottom", anchor: .bottom) }
                    .onAppear { proxy.scrollTo("bottom", anchor: .bottom) }
                }
                Composer(text: $text, busy: busy, focused: $focused) {
                    let t = text
                    text = ""
                    model.chat.send(t, in: threadId)
                }
            } else {
                ContentUnavailableView("Percakapan dihapus", systemImage: "trash")
            }
        }
        .navigationTitle(thread?.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Ubah judul", systemImage: "pencil") {
                        newTitle = thread?.title ?? ""
                        renaming = true
                    }
                    if let t = thread, !t.sessions.isEmpty {
                        Section("Di muse.ai") {
                            ForEach(Array(t.sessions.keys), id: \.self) { id in
                                if let a = model.account(id) {
                                    Label("\(a.label): \(t.sessions[id] ?? "")", systemImage: "link")
                                }
                            }
                        }
                    }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .alert("Judul percakapan", isPresented: $renaming) {
            TextField("Judul", text: $newTitle)
            Button("Simpan") { model.chat.rename(threadId, to: newTitle) }
            Button("Batal", role: .cancel) {}
        }
        .onAppear { model.chat.selectedThreadId = threadId }
    }
}

struct MessageBubble: View {
    @Environment(AppModel.self) private var model
    let message: ChatMessage

    private var account: Account? { message.accountId.flatMap { model.account($0) } }

    var body: some View {
        if message.kind == "note" {
            Text(message.text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
        } else if message.role == "user" {
            HStack {
                Spacer(minLength: 48)
                Text(message.text)
                    .padding(.horizontal, 14).padding(.vertical, 10)
                    .background(Color.accentColor.opacity(0.9), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .foregroundStyle(.white)
                    .textSelection(.enabled)
            }
        } else {
            HStack(alignment: .bottom, spacing: 8) {
                if let a = account {
                    AvatarView(account: a, size: 26, showStatus: false)
                } else {
                    Circle().fill(Color.secondary.opacity(0.3)).frame(width: 26, height: 26)
                }
                VStack(alignment: .leading, spacing: 4) {
                    if let label = account?.label ?? message.accountLabel {
                        Text(label).font(.caption2.weight(.semibold))
                            .foregroundStyle(account.map { AccountPalette.color($0.colorIndex) } ?? .secondary)
                    }
                    Text(message.text)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .textSelection(.enabled)
                }
                Spacer(minLength: 32)
            }
        }
    }
}

struct ThinkingRow: View {
    @Environment(AppModel.self) private var model
    let events: [TurnEvent]
    let draft: String?

    private var status: String {
        for e in events.reversed() {
            switch e {
            case .connecting(let id): return "Menghubungkan \(model.account(id)?.label ?? "")…"
            case .handoff(let id, let n): return "Mengirim \(n) pesan konteks ke \(model.account(id)?.label ?? "")…"
            case .failover(_, let to, let reason): return "Dialihkan ke \(model.account(to)?.label ?? ""): \(reason)"
            case .thinking(let id): return "\(model.account(id)?.label ?? "Muse") sedang berpikir…"
            case .draft: return "Sedang menulis…"
            case .reply: return "Menunggu lanjutan…"
            default: continue
            }
        }
        return "Menyiapkan…"
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            ProgressView().controlSize(.small)
            VStack(alignment: .leading, spacing: 4) {
                Text(status).font(.caption).foregroundStyle(.secondary)
                if let d = draft, !d.isEmpty {
                    Text(d).font(.body).foregroundStyle(.secondary)
                        .padding(.horizontal, 14).padding(.vertical, 10)
                        .background(Color(.secondarySystemBackground).opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            Spacer()
        }
        .padding(.vertical, 4)
    }
}

struct Composer: View {
    @Environment(AppModel.self) private var model
    @Binding var text: String
    let busy: Bool
    var focused: FocusState<Bool>.Binding
    let onSend: () -> Void

    var body: some View {
        VStack(spacing: 6) {
            if let a = model.activeAccount, model.settings.mode == .switchMode {
                HStack(spacing: 6) {
                    Circle().fill(AccountPalette.color(a.colorIndex)).frame(width: 8, height: 8)
                    Text("Dijawab oleh \(a.label)").font(.caption2).foregroundStyle(.secondary)
                    if a.displayState().needsLogin {
                        Text("· perlu login").font(.caption2).foregroundStyle(.red)
                    }
                    Spacer()
                }
                .padding(.horizontal, 16)
            }
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Tulis pesan…", text: $text, axis: .vertical)
                    .lineLimit(1...6)
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .focused(focused)
                    .disabled(busy)
                Button(action: onSend) {
                    Image(systemName: busy ? "hourglass" : "arrow.up.circle.fill")
                        .font(.system(size: 30))
                }
                .disabled(busy || text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                .accessibilityLabel("Kirim")
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 8)
        }
        .padding(.top, 6)
        .background(.bar)
    }
}
