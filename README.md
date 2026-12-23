# MusePool iOS

Aplikasi iPhone native (Swift, SwiftUI) untuk memegang banyak akun muse.ai sekaligus dan berpindah akun dalam
satu–dua ketukan. Spesifikasi lengkap ada di [PRD.md](PRD.md). Ini **Fase 1 (MVP)**: shell native + satu sesi
web muse.ai terisolasi per akun. Untuk pemakaian pribadi, dipasang langsung dari Xcode ke iPhone.

## Isi repo

| Path | Isi |
|---|---|
| `project.yml` | Spesifikasi XcodeGen. `xcodegen generate` menghasilkan `MusePool.xcodeproj`. |
| `MusePool/App` | Entry point, `AppModel` (state, switch, sesi, hapus, kunci), tema, logger. |
| `MusePool/UI` | SwiftUI: header + switcher, tab Chat (web view), Akun, Pengaturan, login, tempel cookie. |
| `MusePool/Web` | `WKWebsiteDataStore(forIdentifier:)` per akun, LRU web view, pembatasan navigasi, pembaca cookie. |
| `MusePool/Security` | Keychain per akun, Face ID. |
| `MusePool/Resources` | `demo.html` (akun demo offline), asset catalog. |
| `Packages/MusePoolCore` | Logika murni tanpa UIKit: model akun, store JSON, parser cookie (3 format), penilaian sesi, redaksi. |
| `scripts/check-core.sh` | Membangun `MusePoolCore` dengan `swiftc` dan menjalankan 78 pemeriksaan. Jalan tanpa Xcode. |

## Prasyarat di Mac ini

Mac pengembangan: MacBook Pro 2017, macOS 13.7. Itu versi macOS tertinggi untuk hardware ini, sehingga Xcode
tertinggi yang bisa dipasang adalah **Xcode 15.2** (SDK iOS 17.2, Swift 5.9). Karena itu target minimum app
adalah iOS 17.0 dan bahasa Swift 5.9.

1. **Pasang Xcode 15.2.** Bukan dari App Store (yang di sana butuh macOS 14). Unduh `Xcode_15.2.xip` dari
   <https://developer.apple.com/download/all/?q=Xcode%2015.2> (login Apple ID), buka xip-nya, pindahkan
   `Xcode.app` ke `/Applications`, lalu:
   ```sh
   sudo xcode-select -s /Applications/Xcode.app
   sudo xcodebuild -license accept
   xcodebuild -runFirstLaunch
   ```
   Butuh ruang disk sekitar 3,5 GB untuk xip + 12 GB untuk Xcode. Disk saat ini tersisa ±16 GB: kosongkan
   dulu agar aman (hapus xip setelah dibuka).
2. **XcodeGen** sudah terpasang di `~/.local/bin/xcodegen` (versi 2.42.0, biner terakhir yang jalan di macOS 13).

## Membangun dan memasang ke iPhone

```sh
cd ~/Workdspaces/AI/muse-ios
xcodegen generate          # ulangi setiap kali menambah/menghapus file sumber
open MusePool.xcodeproj
```

Di Xcode:

1. Target **MusePool** → tab **Signing & Capabilities** → pilih **Team** (Apple ID pribadi gratis cukup; Xcode
   membuat "Personal Team"). Bila bundle id `id.musepool.app` bentrok, ganti di `project.yml` lalu generate ulang.
2. Hubungkan iPhone 15 lewat USB-C, buka kunci, pilih **Trust**. Di iPhone: Settings → Privacy & Security →
   **Developer Mode** → aktif (iPhone restart).
3. Pilih iPhone sebagai destination, tekan **Run**. Pertama kali: Settings → General → VPN & Device Management →
   percaya sertifikat pengembang.

Catatan sertifikat gratis: app harus dipasang ulang dari Xcode setiap 7 hari. Dengan Apple Developer Program
berbayar masa berlakunya 1 tahun.

### Versi iOS di iPhone menentukan jalur pemasangan

Cek Settings → General → About → **iOS Version** di iPhone.

| iOS di iPhone 15 | Yang terjadi dengan Xcode 15.2 | Jalur |
|---|---|---|
| 17.x | Didukung langsung. | Run dari Xcode seperti di atas. |
| 18.x atau 26.x | Xcode 15.2 tidak bisa debug/run ke perangkat (butuh DeviceSupport iOS 18+). Build tetap bisa. | (a) Archive → Export (Development) → pasang IPA dengan **Sideloadly** atau **AltStore** (keduanya jalan di macOS 13, memakai Apple ID gratis); atau (b) salin folder DeviceSupport iOS yang sesuai dari Xcode 16/26 ke `Xcode.app/Contents/Developer/Platforms/iPhoneOS.platform/DeviceSupport/` (tidak resmi, sering berhasil). |

Build untuk perangkat dari terminal (tanpa signing, untuk dicek kompilasinya):

```sh
xcodebuild -project MusePool.xcodeproj -scheme MusePool -sdk iphoneos -configuration Debug \
  CODE_SIGNING_ALLOWED=NO build
```

## Memeriksa logika inti tanpa Xcode

```sh
scripts/check-core.sh
```

Mengompilasi `Packages/MusePoolCore` dengan `swiftc` dari Command Line Tools dan menjalankan pemeriksaan
parser cookie, store, urutan akun, penilaian sesi, redaksi, dan decoding toleran. Harus berakhir `OK: 78 checks passed`.

## Cara pakai singkat

- **Tambah akun:** tab Akun → **+** → label dan warna → **Lanjut ke login muse.ai** → login seperti biasa. Layar
  login menutup sendiri saat cookie `hatch_sess` terdeteksi. Alternatif: **Tempel cookie** (`a=b; c=d`, JSON,
  atau jar Netscape dari `muse-cli auth export` / Muara).
- **Pindah akun:** tahan avatar di header, atau geser header ke kiri/kanan, atau ketuk ikon panah di header.
- **Sesi habis:** badge merah "Perlu login" + banner di atas chat → **Login ulang** hanya untuk akun itu.
- **Hapus akun:** geser kiri di daftar akun → Hapus → konfirmasi bernama. Data store WebKit, Keychain, dan
  catatan akun dihapus dari iPhone; akun di muse.ai tidak berubah.
- **Kunci:** Pengaturan → Kunci dengan Face ID.
- **Demo:** layar sambutan → **Coba mode demo** untuk mencoba switch tanpa akun asli.

## Yang belum ada (Fase 2–3 di PRD)

Chat native dan handoff transkrip saat switch, mode Merge dengan failover, approvals gabungan, widget dan
Shortcuts, impor dari Muara. Semua butuh klien gateway native (port muse-cli) dan spike S1 di PRD §13.
