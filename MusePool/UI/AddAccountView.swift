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
                Section("Account") {
                    TextField("Label, e.g. Personal or Work", text: $label)
                        .focused($labelFocused)
                        .submitLabel(.done)
                    ColorPickerRow(selected: colorIndex) { colorIndex = $0 }
                }
                Section {
                    Toggle("Demo account (offline)", isOn: $demo)
                } footer: {
                    Text("A demo account uses a mock page with no network, to try switching without a real account.")
                }
                Section {
                    Button {
                        create(thenLogin: true)
                    } label: {
                        Label(demo ? "Create demo account" : "Continue to muse.ai login",
                              systemImage: demo ? "wand.and.stars" : "person.badge.key")
                    }
                    if !demo {
                        Button {
                            create(thenLogin: false)
                        } label: {
                            Label("Paste cookies instead", systemImage: "doc.on.clipboard")
                        }
                    }
                }
                .disabled(label.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .navigationTitle("Add account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .onAppear {
                colorIndex = model.store.nextColorIndex()
                labelFocused = true
            }
            .alert("Cannot add account",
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
