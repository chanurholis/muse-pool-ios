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
                        Label("Paste from clipboard", systemImage: "doc.on.clipboard")
                    }
                } header: {
                    Text("Cookies for \(account.label)")
                } footer: {
                    Text("Accepted formats: an \"a=b; c=d\" line, a JSON object, or a Netscape jar (muse-cli / Muara export). The hatch_sess cookie is required. Values are stored only in this account's data and the device Keychain.")
                }
                Section {
                    Button {
                        Task { await submit() }
                    } label: {
                        if working { ProgressView() } else { Text("Apply cookies") }
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || working)
                }
            }
            .navigationTitle("Paste cookies")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .alert("Cookies cannot be used",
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
