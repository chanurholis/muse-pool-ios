import SwiftUI
import MusePoolCore

/// FR-01: label + colour, then straight into the login web view (or paste cookies).
struct AddAccountView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var label = ""
    @State private var colorIndex = 0
    @State private var demo = false
    @State private var errorMessage: String?
    @FocusState private var labelFocused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section("Akun") {
                    TextField("Label, mis. Pribadi atau Kerja", text: $label)
                        .focused($labelFocused)
                        .submitLabel(.done)
                    ColorPickerRow(selected: colorIndex) { colorIndex = $0 }
                }
                Section {
                    Toggle("Akun demo (offline)", isOn: $demo)
                } footer: {
                    Text("Akun demo memakai halaman tiruan tanpa jaringan, untuk mencoba pindah akun tanpa akun asli.")
                }
                Section {
                    Button {
                        create(thenLogin: true)
                    } label: {
                        Label(demo ? "Buat akun demo" : "Lanjut ke login muse.ai",
                              systemImage: demo ? "wand.and.stars" : "person.badge.key")
                    }
                    if !demo {
                        Button {
                            create(thenLogin: false)
                        } label: {
                            Label("Tempel cookie sebagai gantinya", systemImage: "doc.on.clipboard")
                        }
                    }
                }
                .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .navigationTitle("Tambah akun")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Batal") { dismiss() }
                }
            }
            .onAppear {
                colorIndex = model.store.nextColorIndex()
                labelFocused = true
            }
            .alert("Tidak bisa menambah akun",
                   isPresented: Binding(get: { errorMessage != nil }, set: { if !$0 { errorMessage = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func create(thenLogin: Bool) {
        do {
            let account = try model.addAccount(label: label, colorIndex: colorIndex, demo: demo)
            if demo {
                dismiss()
            } else {
                model.present(thenLogin ? .login(account) : .paste(account))
            }
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
