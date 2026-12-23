import SwiftUI
import MusePoolCore

/// FR-12: paste `a=b; c=d`, JSON, or a Netscape jar. `hatch_sess` is required.
struct PasteCookieView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let account: Account

    @State private var text = ""
    @State private var working = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextEditor(text: $text)
                        .frame(minHeight: 160)
                        .font(.system(.footnote, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Button {
                        if let s = UIPasteboard.general.string { text = s }
                    } label: {
                        Label("Tempel dari papan klip", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Cookie untuk \(account.label)")
                } footer: {
                    Text("Format yang diterima: baris \"a=b; c=d\", objek JSON, atau jar Netscape (ekspor muse-cli / Muara). Cookie hatch_sess wajib ada. Nilainya hanya disimpan di data akun ini dan Keychain perangkat.")
                }
                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        if working { ProgressView() } else { Text("Pasang cookie") }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
                }
            }
            .navigationTitle("Tempel cookie")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
            }
            .alert("Cookie tidak bisa dipakai",
                   isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func submit() async {
        working = true
        defer { working = false }
        do {
            try await model.importCookies(text, into: account.id)
            text = ""
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
