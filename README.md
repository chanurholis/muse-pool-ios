# MusePool iOS

Aplikasi iPhone native (Swift, SwiftUI) untuk memegang banyak akun muse.ai sekaligus dan berpindah akun dalam
satu–dua ketukan. Spesifikasi lengkap ada di [PRD.md](PRD.md). Pemakaian pribadi: dipasang langsung dari Xcode
ke iPhone, tidak lewat App Store.

Tiga fase PRD sudah ditulis:

| Fase | Isi | Status |
|---|---|---|
| 1 | Shell native + satu sesi web muse.ai terisolasi per akun, switcher, Keychain, Face ID, demo. | Kode lengkap; UI belum dikompilasi (Xcode belum terpasang di Mac ini). |
| 2 | Klien gateway native (port muse-cli: Noise XX, protobuf, rute), chat native, hand-over transkrip saat ganti akun, persetujuan lintas akun. | Logika inti lolos pemeriksaan otomatis termasuk interop dengan library Python muse-cli; UI belum dikompilasi; belum pernah diuji ke muse.ai sungguhan. |
| 3 | Mode Gabung (prioritas/bergilir) dengan failover dan cooldown, ekspor–impor akun dari Muara (terenkripsi), Shortcuts/App Intents, widget Home Screen. | Logika inti dan alat ekspor teruji; UI, widget, dan intents belum dikompilasi. |

## Isi repo

| Path | Isi |
|---|---|
| `project.yml` | Spesifikasi XcodeGen (target app + widget). `xcodegen generate` menghasilkan `MusePool.xcodeproj`. |
| `MusePool/App` | `AppModel` (akun, switch, sesi, kunci), `ChatModel` (thread, giliran, persetujuan), adaptor URLSession untuk gateway, tema, logger. |
| `MusePool/UI` | SwiftUI: header + switcher, tab Chat (web atau native), Akun, Pengaturan, login, tempel cookie, persetujuan, impor bundle. |
| `MusePool/Web` | `WKWebsiteDataStore(forIdentifier:)` per akun, LRU web view, pembatasan navigasi, pembaca cookie. |
| `MusePool/Security` | Keychain per akun, Face ID. |
| `MusePool/Intents` | App Intents "Ganti akun MusePool" dan "Akun MusePool berikutnya", penyimpanan bersama untuk widget. |
| `MusePool/Resources` | `demo.html` (akun demo offline), `routes.json` (tabel rute gateway dari muse-cli, MIT), asset catalog. |
| `MusePoolWidget` | Ekstensi WidgetKit: akun aktif + status pool, tautan `musepool://switch/<id>`. |
| `Packages/MusePoolCore` | Logika murni tanpa UIKit: model akun, store JSON, parser cookie, penilaian sesi, redaksi, **Noise XX**, **protobuf wire**, **rute + auth + sesi gateway**, klien gateway, model chat/persetujuan, hand-over, router + cooldown, thread store, mesin giliran, bundle ekspor, snapshot widget. |
| `Packages/MusePoolCore/Sources/CoreCheck` | 241 pemeriksaan otomatis (tanpa XCTest), termasuk gateway palsu berprotokol penuh dan interop Python. |
| `scripts/check-core.sh` | Membangun `MusePoolCore` dengan `swiftc` dan menjalankan CoreCheck. Jalan tanpa Xcode. |
| `scripts/interop/` | `noise_peer.py` dan `proto_check.py`: dipakai CoreCheck untuk membandingkan implementasi Swift dengan library `noise` dan deskriptor protobuf asli muse-cli. |
| `scripts/export-from-muara.sh` | Alat Mac: ekspor akun Muara ke bundle `.mpx` terenkripsi untuk diimpor di iPhone. `scripts/check-export.sh` mengujinya dengan fixture. |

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

1. Target **MusePool** dan **MusePoolWidget** → tab **Signing & Capabilities** → pilih **Team** (Apple ID pribadi
   gratis cukup; Xcode membuat "Personal Team"). Bila bundle id `id.musepool.app` bentrok, ganti di `project.yml`
   lalu generate ulang. Kedua target memakai App Group `group.id.musepool`; bila Personal Team menolak App Group,
   hapus dependensi `MusePoolWidget` dan target widget dari `project.yml` (app tetap jalan tanpa widget).
2. Hubungkan iPhone 15 lewat USB-C, buka kunci, pilih **Trust**. Di iPhone: Settings → Privacy & Security →
   **Developer Mode** → aktif (iPhone restart).
3. Pilih iPhone sebagai destination, tekan **Run**. Pertama kali: Settings → General → VPN & Device Management →
   percaya sertifikat pengembang.

Catatan sertifikat gratis: app harus dipasang ulang dari Xcode setiap 7 hari. Dengan Apple Developer Program
berbayar masa berlakunya 1 tahun.

Kompilasi pertama kemungkinan menemukan kesalahan kecil di kode UI karena belum pernah dikompilasi; logika di
`MusePoolCore` sudah dikompilasi dan diuji di macOS.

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
scripts/check-core.sh      # harus berakhir: OK: 241 checks passed
scripts/check-export.sh    # alat ekspor Muara dengan fixture; harus berakhir: OK: export tool checks passed
```

`check-core.sh` mengompilasi `Packages/MusePoolCore` dengan `swiftc` dari Command Line Tools dan menjalankan:

- Fase 1: parser cookie (3 format), store, urutan akun, penilaian sesi, redaksi, decoding toleran.
- Fase 2: handshake Noise XX dan transport AES-GCM (uji sendiri + **interop dengan library `noise` Python milik
  muse-cli**, kedua arah), codec protobuf (interop dengan deskriptor `desc0.bin`/`desc1.bin` asli, termasuk
  reassembly 3 chunk), pembangunan path/query rute, rantai token HTTPS dengan transport palsu, sesi gateway
  (korelasi stream, body berpotongan, 404, timeout, panggilan paralel), klien gateway (retry 503 + wake VM,
  403 → auth, identity, sessions, history, send, approvals, decide), parsing pesan/sesi/persetujuan.
- Fase 3: hand-over (format Muara, 1.500/6.000 karakter), router Switch/Merge (prioritas, bergilir, cooldown),
  tabel cooldown, thread store, mesin giliran (A→B→A, failover sebelum kirim, tanpa failover setelah kirim, auth,
  sesi hilang dibuat ulang), ujung ke ujung dari mesin giliran sampai VM palsu lewat Noise + protobuf, bundle
  ekspor (PBKDF2 + AES-GCM), snapshot widget dan deep link.

Interop Python dilewati (dengan pesan `skip:`) bila `~/.local/share/uv/tools/muse-cli` tidak ada; atur
`MUSEPOOL_PYTHON` dan `MUSE_CLI_PKG` untuk lokasi lain. Tidak ada pemeriksaan yang menghubungi muse.ai.

## Cara pakai singkat

- **Tambah akun:** tab Akun → **+** → label dan warna → **Lanjut ke login muse.ai** → login seperti biasa. Layar
  login menutup sendiri saat cookie `hatch_sess` terdeteksi. Alternatif: **Tempel cookie** (`a=b; c=d`, JSON,
  atau jar Netscape dari `muse-cli auth export` / Muara).
- **Pindah akun:** tahan avatar di header, atau geser header ke kiri/kanan, atau ketuk ikon panah di header.
  Dari luar app: widget Home Screen (ketuk = akun berikutnya, avatar = akun itu), Shortcuts "Ganti akun MusePool",
  atau `musepool://switch/<uuid>`.
- **Chat web (bawaan):** tab Chat menampilkan muse.ai asli milik akun aktif.
- **Chat native:** Pengaturan → **Chat native**. Tab Chat berubah menjadi daftar percakapan milik pool. Pesan
  dijawab akun aktif (mode Pindah). Bila percakapan terakhir dijawab akun lain, app bertanya dulu lalu mengirim
  transkrip singkat sebagai konteks ke akun baru (hand-over), dan menyimpan `session_id` muse.ai per akun.
- **Mode Gabung:** Pengaturan → Mode **Gabung** + strategi. Setiap pesan dijawab akun pertama yang tersedia;
  gagal sebelum pesan terkirim (login habis, 429, 5xx, timeout) → akun itu masuk cooldown dan pesan dialihkan ke
  akun berikutnya dengan catatan "Dialihkan dari …". Setelah pesan terkirim tidak pernah dialihkan. Prioritas
  diatur di detail akun.
- **Persetujuan:** daftar persetujuan sentinel dari semua akun online dalam satu layar, dengan label akun.
- **Impor dari Muara:** di Mac `scripts/export-from-muara.sh --out ~/Desktop/musepool-export.mpx` (membaca
  `~/.muara`, minta kata sandi, hasil terenkripsi 0600), kirim file ke iPhone, lalu Pengaturan → **Impor dari
  Muara…** → pilih file / tempel → kata sandi → pilih akun. Cookie masuk Keychain perangkat ini saja.
- **Sesi habis:** badge merah "Perlu login" + banner di atas chat → **Login ulang** hanya untuk akun itu.
- **Hapus akun:** geser kiri di daftar akun → Hapus → konfirmasi bernama. Data store WebKit, Keychain, koneksi
  gateway, dan catatan akun dihapus dari iPhone; akun di muse.ai tidak berubah.
- **Kunci:** Pengaturan → Kunci dengan Face ID.
- **Demo:** layar sambutan → **Coba mode demo**; akun demo juga bekerja di chat native (jawaban gema offline).

## Yang belum diverifikasi

- Seluruh kode UI (SwiftUI, WebKit, WidgetKit, App Intents) belum pernah dikompilasi: butuh Xcode 15.2.
- Klien gateway belum pernah terhubung ke muse.ai sungguhan. Protokolnya diport dari muse-cli 0.3.33 dan diuji
  melawan library yang sama, tetapi dua risiko tetap ada: muse.ai bisa menolak sidik jari TLS/HTTP URLSession
  (muse-cli memakai impersonasi Chrome), dan protokol tidak resmi bisa berubah sewaktu-waktu. Bila gagal, chat
  web tetap bekerja.
- App Group untuk widget bergantung pada kemampuan tim Apple ID yang dipakai.
- FR-54 (badge unread lewat `BGAppRefreshTask`) belum dibuat; `unreadCount()` sudah tersedia di klien.
