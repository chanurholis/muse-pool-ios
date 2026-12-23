import SwiftUI
import MusePoolCore

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var copied = false

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker("Mode", selection: $model.settings.mode) {
                    Text("Pindah (satu akun aktif)").tag(PoolMode.switchMode)
                    Text("Gabung (otomatis)").tag(PoolMode.merge)
                }
                if model.settings.mode == .merge {
                    Picker("Strategi", selection: $model.settings.strategy) {
                        Text("Prioritas").tag(PoolStrategy.priority)
                        Text("Bergilir").tag(PoolStrategy.roundRobin)
                    }
                }
                Toggle("Chat native (tanpa web)", isOn: $model.settings.nativeChat)
                if model.settings.nativeChat {
                    Toggle("Konfirmasi sebelum oper konteks", isOn: $model.settings.confirmHandoff)
                }
            } header: {
                Text("Pool")
            } footer: {
                Text(model.settings.nativeChat
                     ? "Chat native bicara langsung ke gateway muse.ai (protokol tidak resmi, bisa berubah). Mode Gabung dan failover hanya berlaku di chat native; prioritas akun diatur di detail akun."
                     : "Chat web menampilkan muse.ai asli per akun. Nyalakan chat native untuk mode Gabung, failover otomatis, dan persetujuan lintas akun.")
            }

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
                Button("Impor dari Muara…", systemImage: "square.and.arrow.down") { model.present(.importBundle) }
                Button("Persetujuan", systemImage: "hand.raised") { model.present(.approvals) }
            } header: {
                Text("Pool lintas perangkat")
            } footer: {
                Text("Ekspor akun dari Muara di Mac dengan scripts/export-from-muara.sh, lalu impor di sini dengan kata sandi bundle. Shortcuts: \"Ganti akun MusePool\" dan \"Akun MusePool berikutnya\" tersedia di aplikasi Shortcuts dan Action Button; widget Home Screen menampilkan akun aktif.")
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
