import SwiftUI
import MusePoolCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section("Saat dibuka") {
                Picker("Akun saat dibuka", selection: $model.settings.openWithAccountId) {
                    Text("Akun terakhir dipakai").tag(UUID?.none)
                    ForEach(model.accounts) { a in
                        Text(a.label).tag(Optional(a.id))
                    }
                }
            }

            Section {
                Stepper("Akun siap pakai: \(model.settings.warmLimit)",
                        value: $model.settings.warmLimit, in: PoolSettings.warmLimitRange)
            } header: {
                Text("Performa")
            } footer: {
                Text("Berapa akun yang tetap dimuat di memori supaya pindah akun instan. Lebih banyak berarti memori lebih besar; saat memori menipis, akun yang tidak aktif dilepas otomatis.")
            }

            Section("Keamanan") {
                Toggle("Kunci dengan Face ID / kode sandi", isOn: $model.settings.appLockEnabled)
                    .disabled(!AppLock.canLock)
                if model.settings.appLockEnabled {
                    Picker("Kunci lagi setelah", selection: $model.settings.autoLockMinutes) {
                        ForEach(PoolSettings.autoLockChoices, id: \.self) { m in
                            Text(m == 0 ? "Segera" : "\(m) menit").tag(m)
                        }
                    }
                }
                if !AppLock.canLock {
                    Text("Atur kode sandi perangkat dulu untuk memakai kunci.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }

            Section("Sesi") {
                Button("Periksa semua sesi sekarang") {
                    Task { await model.checkAllSessions() }
                }
            }

            Section {
                Button(copied ? "Tersalin" : "Salin diagnostik") {
                    UIPasteboard.general.string = model.diagnosticsText()
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(2))
                        copied = false
                    }
                }
            } header: {
                Text("Diagnostik")
            } footer: {
                Text("Ringkasan status akun tanpa nilai cookie atau token.")
            }

            Section("Tentang") {
                LabeledContent("Versi", value: versionText)
                LabeledContent("Akun", value: "\(model.accounts.count) dari \(PoolStore.maxAccounts)")
                LabeledContent("Akun siap pakai saat ini", value: "\(model.web.warmIds.count)")
            }
        }
        .navigationTitle("Pengaturan")
    }

    private var versionText: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "?"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "?"
        return "\(short) (\(build))"
    }
}
