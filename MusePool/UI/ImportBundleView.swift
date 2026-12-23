import SwiftUI
import UniformTypeIdentifiers
import MusePoolCore

/// Phase 3: import accounts exported from Muara (`scripts/export-from-muara.sh`), from a file or pasted text.
struct ImportBundleView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var passphrase = ""
    @State private var picking = false
    @State private var error: String?
    @State private var preview: ExportPayload?
    @State private var selected: Set<Int> = []
    @State private var importing = false

    var body: some View {
        NavigationStack {
            Form {
                if let p = preview {
                    Section("Accounts in the bundle (\(p.accounts.count))") {
                        ForEach(Array(p.accounts.enumerated()), id: \.offset) { i, a in
                            Toggle(isOn: Binding(get: { selected.contains(i) }, set: { on in if on { selected.insert(i) } else { selected.remove(i) } })) {
                                VStack(alignment: .leading) {
                                    Text(a.label)
                                    Text("priority \(a.priority)\(a.enabled ? "" : " · disabled in Muara")").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                            .disabled(model.accounts.contains { $0.label.caseInsensitiveCompare(a.label) == .orderedSame })
                        }
                    }
                    Section {
                        Button(importing ? "Importing…" : "Import \(selected.count) account\(selected.count == 1 ? "" : "s")") { Task { await doImport(p) } }
                            .disabled(selected.isEmpty || importing)
                    } footer: {
                        Text("Accounts whose label already exists are skipped. Cookies go into this device's Keychain only, then the session is checked.")
                    }
                } else {
                    Section {
                        Button("Choose .mpx file…", systemImage: "doc") { picking = true }
                        TextEditor(text: $text)
                            .font(.system(.footnote, design: .monospaced))
                            .frame(minHeight: 100)
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                    } header: {
                        Text("Bundle")
                    } footer: {
                        Text("On the Mac: scripts/export-from-muara.sh --out musepool-export.mpx, then send the file to this device (AirDrop) or paste its contents here.")
                    }
                    Section("Bundle passphrase") {
                        SecureField("Passphrase", text: $passphrase)
                    }
                    Section {
                        Button("Open bundle") { open() }
                            .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || passphrase.isEmpty)
                    }
                }
                if let e = error {
                    Section { Text(e).foregroundStyle(.red).font(.footnote) }
                }
            }
            .navigationTitle("Import from Muara")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarLeading) { Button("Close") { dismiss() } } }
            .fileImporter(isPresented: $picking, allowedContentTypes: [.data, .plainText], allowsMultipleSelection: false) { result in
                if case .success(let urls) = result, let url = urls.first {
                    let ok = url.startAccessingSecurityScopedResource()
                    defer { if ok { url.stopAccessingSecurityScopedResource() } }
                    if let d = try? Data(contentsOf: url), d.count <= ExportBundle.maxBytes {
                        text = String(decoding: d, as: UTF8.self)
                    } else {
                        error = "The file could not be read."
                    }
                }
            }
        }
    }

    private func open() {
        error = nil
        do {
            let p = try ExportBundle.open(try ExportBundle.decodeText(text), passphrase: passphrase)
            preview = p
            selected = Set(p.accounts.indices.filter { i in
                !model.accounts.contains { $0.label.caseInsensitiveCompare(p.accounts[i].label) == .orderedSame }
            })
            passphrase = ""
            text = ""
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func doImport(_ p: ExportPayload) async {
        importing = true
        defer { importing = false }
        var added = 0
        for i in selected.sorted() {
            let a = p.accounts[i]
            do {
                try await model.importAccount(a)
                added += 1
            } catch {
                self.error = "\(a.label): \(error.localizedDescription)"
            }
        }
        if added > 0 {
            model.toast = Toast(text: "\(added) account\(added == 1 ? "" : "s") imported", colorIndex: nil)
            dismiss()
        }
    }
}
