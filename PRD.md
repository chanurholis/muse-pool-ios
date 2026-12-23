# PRD: MusePool iOS — Multi-Account muse.ai untuk iPhone 15 (Native Swift)

| | |
|---|---|
| Versi | 0.1 (draft untuk review) |
| Tanggal | 23 Desember 2026 |
| Platform | iOS native (Swift 6, SwiftUI). Perangkat acuan: iPhone 15 |
| Proyek terkait | Muara (`~/Workdspaces/AI/muara`, modul `muse.rs`, `muse_chat.rs`, `muse_login.rs`), muse-cli 0.3.33 |
| Status | Menunggu keputusan arsitektur Fase 2 dan model distribusi (lihat §14) |

---

## 1. Ringkasan

MusePool adalah aplikasi iOS native yang menampung banyak akun muse.ai dalam satu **account pool** dan
memungkinkan pengguna **berpindah akun dalam satu atau dua ketukan**, tanpa logout–login ulang. Tiap akun punya
cookie, token, cache, dan riwayat yang **terisolasi penuh**. Aplikasi ini adalah padanan mobile dari fitur
Account Pool muse.ai yang sudah ada di Muara (desktop).

Rekomendasi arsitektur bertahap:

- **Fase 1 (MVP):** shell native + satu sesi web muse.ai terisolasi per akun (`WKWebsiteDataStore(forIdentifier:)`).
  Login langsung di dalam app, switch instan, status akun, Face ID. Risiko protokol nol karena memakai web app
  resmi muse.ai apa adanya.
- **Fase 2:** klien gateway native (port dari muse-cli: HTTPS auth → WebSocket + Noise-XX → protobuf) untuk
  UI chat native, **handoff transkrip saat switch** (paritas mode Switch Muara), dan approvals lintas akun.
- **Fase 3:** mode **Merge** (auto-pilih akun + failover sebelum pesan terkirim), widget, Shortcuts, impor dari Muara.

Goal utama yang harus tercapai di Fase 1: **satu aplikasi, banyak akun, pindah akun semudah pindah tab.**

---

## 2. Latar belakang dan masalah

**muse.ai adalah Meta Muse**, agen AI personal yang diumumkan Meta pada September 2026 (rilis bertahap, Amerika
Serikat lebih dulu) dan tersedia di iOS, Android, web (`muse.ai`), dan WhatsApp. Setiap pengguna mendapat satu
VM cloud khusus ("Muse Secure VM") yang menjalankan agennya. App resmi iOS mensyaratkan iOS 18 ke atas, gratis
dengan langganan berbayar. Sumber: [about.fb.com](https://about.fb.com/news/2026/09/introducing-muse-personal-ai-agent/),
[App Store](https://apps.apple.com/app/6760173601), [Axios](https://axios.com/2026/09/08/meta-debuts-muse-personal-ai-agent).

**Yang sudah ada di Muara (desktop):**

- Pool akun muse.ai dengan dua mode. *Switch*: satu akun aktif; saat pindah, akun baru menerima potongan
  transkrip yang belum ia lihat sehingga percakapan berlanjut mulus. *Merge*: akun dipilih otomatis (priority
  atau round-robin); bila akun gagal **sebelum** pesan terkirim, Muara pindah ke akun berikutnya.
- Satu proses bridge muse-cli per akun dengan `HOME` terpisah, sehingga login, token, dan `node_id` tiap akun
  tidak bercampur. Login diimpor dari profil browser (satu profil per akun) atau tempel cookie (`hatch_sess` wajib).
- Aturan cooldown saat gagal: `auth` 600 s, HTTP 429 120 s, 5xx 30 s, timeout/closed 30 s.

**Masalah di iPhone hari ini:**

1. App resmi Muse hanya memegang satu akun. Pindah akun berarti logout–login, kehilangan konteks, dan mengulang 2FA.
2. Alternatifnya memakai beberapa browser atau profil, yang tidak praktis di iOS dan tidak menunjukkan status
   akun (sesi kedaluwarsa, cooldown, approval tertunda).
3. Pengguna Muara yang sudah terbiasa dengan pool di desktop tidak punya padanannya saat mobile.

**Peluang teknis:** iOS 17+ menyediakan `WKWebsiteDataStore(forIdentifier:)`, yaitu data store WebKit persisten
dan terisolasi per UUID. Ini memberi "satu browser terpisah per akun" secara native, tanpa ekspor cookie dari
desktop.

---

## 3. Tujuan dan metrik keberhasilan

| ID | Tujuan | Metrik | Target |
|---|---|---|---|
| G1 | Switch akun cepat | Ketukan dari layar mana pun sampai akun tujuan aktif | ≤ 2 ketukan |
| G2 | Switch terasa instan | Waktu dari ketuk sampai UI akun tujuan interaktif | < 300 ms (akun warm), < 2 s (cold) |
| G3 | Isolasi sesi | Kebocoran cookie/token/cache antar akun pada uji isolasi | 0 kasus |
| G4 | Login mandiri | Akun bisa ditambahkan tanpa desktop atau ekspor cookie | 100 % alur login web resmi |
| G5 | Status akun terlihat | Akun yang sesinya kedaluwarsa terdeteksi dan diberi badge | ≤ 1 kali buka app setelah kedaluwarsa |
| G6 | Stabil | Crash-free session (TestFlight) | ≥ 99,5 % |
| G7 | Paritas Muara | Handoff transkrip saat switch (Fase 2), Merge + failover (Fase 3) | Lolos skenario uji §13 |

---

## 4. Non-tujuan

- Bukan pengganti penuh app resmi Muse. Voice call, dictation, media kaya, integrasi kacamata: di luar cakupan.
- Tidak membuat atau mendaftarkan akun muse.ai. Pengguna membawa akun yang sudah ia miliki dan bertanggung
  jawab atas kepatuhan terhadap ketentuan layanan Meta.
- Tidak menyimpan password muse.ai atau Meta. Yang disimpan hanya cookie sesi dan token berumur pendek.
- Tidak ada rekayasa fingerprint perangkat atau anti-deteksi. Isolasi sesi bertujuan agar akun tidak saling
  menimpa, bukan menyamarkan klien. Bila gateway menolak klien native (Fase 2), jalur WKWebView tetap dipakai.
- Tidak ada backend sendiri. Lalu lintas hanya ke domain muse.ai dan metaaivm.com. Opsi "klien Muara remote"
  dibahas sebagai P2 (§14).
- Android, tata letak iPad khusus, watchOS, dan sinkron lintas perangkat: tidak di v1.

---

## 5. Pengguna sasaran dan user stories

**Persona utama: "operator pool".** Punya 2–5 akun muse.ai (pribadi, kerja, uji coba, akun tim), sudah memakai
Account Pool di Muara, dan ingin hal yang sama di saku. Paham konsep cookie dan sesi, tetapi tidak mau mengulang
login tiap pindah akun.

**Persona sekunder: "pengguna dua akun".** Satu akun pribadi, satu akun kerja. Tidak memakai Muara. Ingin yang
sederhana: dua avatar, ketuk untuk pindah.

| ID | User story | Prioritas |
|---|---|---|
| US-1 | Sebagai pengguna, saya menambah akun dengan login langsung di dalam app, lalu memberi label dan warna. | P0 |
| US-2 | Saya berpindah akun dengan menahan avatar di header, lalu mengetuk akun tujuan. | P0 |
| US-3 | Saat berpindah, akun tujuan langsung tampil dengan sesi login yang masih hidup; tidak ada login ulang. | P0 |
| US-4 | Saya melihat akun mana yang sesinya kedaluwarsa, dan login ulang hanya untuk akun itu. | P0 |
| US-5 | Saya menghapus satu akun dan yakin seluruh data akun itu ikut terhapus dari perangkat. | P0 |
| US-6 | Saya mengunci app dengan Face ID agar orang yang memegang iPhone saya tidak bisa membuka akun-akun saya. | P1 |
| US-7 | Saya menempel cookie yang saya ekspor dari Muara atau browser desktop sebagai cara login alternatif. | P1 |
| US-8 | Saat berpindah akun di tengah percakapan, akun baru melanjutkan percakapan tanpa saya mengulang konteks. | P1 (Fase 2) |
| US-9 | Saya melihat semua approval tertunda dari semua akun di satu tempat dan memutuskannya. | P1 (Fase 2) |
| US-10 | Dalam mode Merge, app memilih akun yang sehat sendiri dan pindah otomatis bila sebuah akun gagal sebelum pesan terkirim. | P2 (Fase 3) |
| US-11 | Saya mengucapkan "Hey Siri, pakai akun Kerja di MusePool" atau menekan widget untuk berpindah akun. | P2 |
| US-12 | Saya mencoba app tanpa akun asli lewat mode demo. | P0 (uji dan review) |

---

## 6. Prinsip desain

1. **Akun aktif selalu terlihat.** Avatar berwarna + label akun aktif ada di header setiap layar. Warna akun
   konsisten di seluruh app (header, sheet, badge, widget).
2. **Switch adalah aksi kelas satu.** Satu gestur (tahan avatar) dari layar mana pun. Tidak terkubur di Settings.
3. **Tidak pernah mencampur.** Satu akun, satu data store, satu item Keychain. Hapus akun = hapus semuanya.
4. **Status jujur.** Badge menyatakan apa adanya: online, perlu login ulang, cooldown sampai jam berapa, offline.
5. **Ikuti pola Muara.** Istilah (Switch, Merge, priority, round-robin, cooldown), format handoff, dan aturan
   failover disamakan agar pengguna lintas perangkat tidak belajar dua sistem.
6. **Native di mana pengguna menyentuh, web di mana risikonya tinggi.** Shell, switcher, status, keamanan:
   native. Isi percakapan: web resmi di Fase 1, native di Fase 2 setelah spike lolos.

---

## 7. Kebutuhan fungsional

Prioritas: P0 wajib untuk rilis fase tersebut, P1 penting, P2 bagus bila ada.

### 7.1 Account pool

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-01 | 1 | P0 | Tambah akun: label (wajib, unik), warna dari palet 8 warna, catatan opsional. | Akun baru muncul di daftar dengan status `new` sampai login selesai. |
| FR-02 | 1 | P0 | Daftar akun dengan urutan manual (drag), label, warna, status, terakhir dipakai. | Urutan tersimpan dan dipakai oleh sheet switcher dan mode Merge. |
| FR-03 | 1 | P0 | Hapus akun dengan konfirmasi bernama ("Hapus akun *Kerja* beserta login dan datanya?"). | Setelah hapus: data store WebKit, item Keychain, baris SwiftData, dan cache file akun itu tidak ada lagi. |
| FR-04 | 1 | P1 | Logout per akun tanpa menghapus akun. | Cookie dihapus, status `auth_needed`, label dan urutan tetap. |
| FR-05 | 1 | P1 | Nonaktifkan akun (`enabled = false`) tanpa logout. | Akun tersembunyi dari switcher cepat dan dilewati mode Merge. |
| FR-06 | 1 | P0 | Batas jumlah akun: 10. | Tombol tambah dinonaktifkan dengan penjelasan saat batas tercapai. |

### 7.2 Login per akun

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-10 | 1 | P0 | Login web di dalam app: `WKWebView` dengan data store milik akun itu membuka `https://muse.ai/`. Pengguna login lewat alur resmi (termasuk 2FA). | Deteksi sukses: cookie `hatch_sess` tidak kosong dan belum kedaluwarsa muncul di `WKHTTPCookieStore` akun itu. Status menjadi `online`. |
| FR-11 | 1 | P0 | Navigasi di web view login dibatasi ke domain muse.ai, meta.com, facebook.com, instagram.com, dan domain penyedia login yang dibutuhkan alur resmi. Tautan lain dibuka di Safari. | Uji: tautan eksternal tidak dimuat di dalam web view. |
| FR-12 | 1 | P1 | Tempel cookie. Terima tiga format yang juga diterima Muara dan muse-cli: baris `a=b; c=d`, objek JSON, jar Netscape. Wajib ada `hatch_sess` tidak kosong. Batas 64 KB. | Cookie disuntikkan ke data store akun (domain `.muse.ai`, `Secure`), lalu pemeriksaan sesi berjalan. Nilai cookie tidak pernah dicatat di log. |
| FR-13 | 1 | P0 | Simpan `hatch_sess` (dan cookie muse.ai lain yang diperlukan) ke Keychain per akun sebagai cadangan; data store WebKit tetap sumber utama. | Setelah reinstall tanpa restore, tidak ada sisa. Setelah app dibunuh dan dibuka lagi, login tetap hidup. |
| FR-14 | 3 | P2 | Impor akun dari Muara: file ekspor terenkripsi (passphrase) dikirim via AirDrop atau Files. | Label, warna, urutan, dan cookie masuk; Muara tidak berubah. |

### 7.3 Switch cepat

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-20 | 1 | P0 | Gestur utama: **tahan avatar akun aktif di header** → sheet switcher (daftar akun: avatar, label, status, badge). Ketuk untuk pindah. | Dari layar mana pun, ≤ 2 ketukan (tahan + ketuk). |
| FR-21 | 1 | P0 | Gestur sekunder: **geser horizontal pada header** untuk pindah ke akun berikutnya/sebelumnya sesuai urutan. | Haptic ringan saat berpindah; indikator titik akun. |
| FR-22 | 1 | P0 | Switch instan: web view akun tujuan yang sudah *warm* langsung ditampilkan; pemeriksaan sesi berjalan di latar. | < 300 ms untuk akun warm, diukur dengan signpost. |
| FR-23 | 1 | P0 | Kebijakan warm: maksimal 3 web view hidup (akun aktif + 2 terakhir dipakai, LRU). Sisanya dibuat saat dibutuhkan dan dihancurkan saat tersingkir atau ada peringatan memori. | Uji dengan 10 akun: memori app tetap di bawah anggaran §9. |
| FR-24 | 1 | P0 | Setelah pindah: toast kecil "Sekarang: *Kerja*", header berganti warna, haptic. | Terlihat ≤ 1,5 s lalu hilang sendiri. |
| FR-25 | 1 | P1 | Akun saat buka app: "akun terakhir dipakai" (bawaan) atau akun tertentu. | Dapat diatur di Pengaturan. |
| FR-26 | 3 | P2 | App Intents: "Pindah ke akun {label}" untuk Siri dan Shortcuts; widget Home/Lock Screen menampilkan akun aktif dan jumlah approval tertunda; Live Activity opsional. | Intent menghormati kunci Face ID: bila app terkunci, akun aktif baru berganti setelah autentikasi berhasil. |

### 7.4 Isolasi sesi

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-30 | 1 | P0 | Satu `WKWebsiteDataStore(forIdentifier: account.id)` per akun. Tidak pernah memakai `.default()` atau `.nonPersistent()` untuk akun asli. | Uji: login di akun A tidak membuat akun B ter-login; `getAllCookies` akun B tidak berisi `hatch_sess` milik A. |
| FR-31 | 1 | P0 | Satu `WKProcessPool`/konfigurasi per akun; `WKWebViewConfiguration` tidak dibagi lintas akun. | Review kode + uji isolasi. |
| FR-32 | 1 | P0 | Hapus akun memanggil `WKWebsiteDataStore.remove(forIdentifier:)` lalu menghapus item Keychain dan baris data akun. Urutan: data store dulu, Keychain, lalu baris. | Setelah hapus, `WKWebsiteDataStore.allDataStoreIdentifiers` tidak memuat UUID akun itu. |
| FR-33 | 2 | P0 | Klien gateway native memakai satu `URLSession` per akun dengan `ephemeral` configuration, cookie disuntik per permintaan, cache dimatikan. | Tidak ada cookie akun lain di header permintaan (uji dengan proxy lokal pada mode demo). |

### 7.5 Status dan kesehatan akun

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-40 | 1 | P0 | Status akun: `new`, `online`, `auth_needed`, `offline`, `cooldown`, `error` (mengikuti nama di Muara). Ditampilkan sebagai badge warna + teks pendek. | Setiap transisi status tercatat di log diagnostik (tanpa nilai cookie). |
| FR-41 | 1 | P0 | Pemeriksaan sesi saat: app ke foreground, setelah switch, dan setiap 15 menit saat app aktif. Fase 1: baca `hatch_sess` (ada, tidak kosong, belum kedaluwarsa) dari data store. Fase 2: `GET https://muse.ai/api/session` ringan dengan cookie akun. | Sesi kedaluwarsa terdeteksi ≤ 1 kali buka app. |
| FR-42 | 1 | P0 | Akun `auth_needed`: ketuk badge → layar login ulang memakai data store yang sama, lalu kembali ke tempat semula. | Login ulang tidak menghapus riwayat web view akun itu. |
| FR-43 | 1 | P1 | Tampilkan waktu kedaluwarsa cookie `hatch_sess` (bila bukan cookie sesi) di detail akun. | Format relatif ("habis dalam 6 hari"). |
| FR-44 | 2 | P1 | Identitas akun dari gateway (`identity`) dan `vm_id` ditampilkan di detail akun untuk membedakan akun yang labelnya mirip. | `vm_id` disensor sebagian di UI. |

### 7.6 Percakapan dan handoff (Fase 2)

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-50 | 2 | P0 | UI chat native per akun: daftar sesi (`sessions.list`), riwayat (`chat.history`), kirim (`send`), draft streaming, pesan final, `idle`. | Paritas fungsi dasar dengan bridge muse-cli: `connect`, `new_chat`, `open`, `send`. |
| FR-51 | 2 | P0 | **Handoff saat switch** di tengah chat. Sebelum pesan pertama ke akun baru, app menyusun konteks dengan format Muara (`handoff()`): header "[Konteks dari Muara: ...]", baris `Pengguna:` dan `Muse (Akun A):`, potong tiap pesan 1.500 karakter, total maksimal 6.000 karakter, yang terbaru dipertahankan. | Akun baru menjawab berdasarkan konteks; baris catatan "Dialihkan ke Akun B" tersimpan di thread lokal. |
| FR-52 | 2 | P0 | Pemetaan thread lokal ↔ `session_id` per akun (`muse_threads` di Muara: `chat_id, account_id, session_id, synced_msg_id`). | Switch bolak-balik A→B→A tidak mengirim ulang konteks yang sudah dilihat A. |
| FR-53 | 2 | P1 | Approvals: baca `egress.approvals` dari tiap akun online, tampilkan daftar gabungan dengan label akun, putuskan lewat `egress.approval.decide`. Badge jumlah tertunda di avatar. | Keputusan dikirim ke akun yang tepat; daftar diperbarui. |
| FR-54 | 2 | P2 | Pembaruan saat app aktif: langganan event gateway per akun online; saat latar, `BGAppRefreshTask` memanggil `chat.unread_count` per akun untuk badge. Tidak ada push server sendiri. | Badge unread per akun muncul di switcher. |

### 7.7 Mode Merge dan failover (Fase 3)

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-60 | 3 | P0 | Pengaturan `mode` (`switch` bawaan, `merge`) dan `strategy` (`priority` bawaan, `round_robin`), nama dan nilai sama dengan Muara. | Tersimpan di Settings; terlihat di header saat Merge aktif ("Merge · priority"). |
| FR-61 | 3 | P0 | Urutan kandidat: hanya akun `enabled` dan `cooldown_until <= now`; `priority` → urut prioritas lalu `last_used`; `round_robin` → rotasi. | Fungsi murni dengan unit test; sama dengan `order()` Muara. |
| FR-62 | 3 | P0 | Failover hanya bila gagal **sebelum** pesan terkirim. Setelah terkirim, tidak pernah pindah (hindari tindakan agen dobel). | Uji demo: akun pertama gagal `auth` → pesan terkirim lewat akun kedua, catatan "Dialihkan dari Akun A: login kedaluwarsa". |
| FR-63 | 3 | P0 | Cooldown: `auth` 600 s (status `auth_needed`), 429 → 120 s, 5xx → 30 s, timeout/closed/internal → 30 s, lainnya 0. `errors` dan `last_error` diperbarui. | Sama dengan aturan Muara; terlihat di detail akun. |

### 7.8 Keamanan, pengaturan, dan diagnostik

| ID | Fase | Prio | Kebutuhan | Kriteria penerimaan |
|---|---|---|---|---|
| FR-70 | 1 | P1 | Kunci app dengan Face ID/passcode (`LocalAuthentication`): saat buka, dan setelah di latar > N menit (0, 1, 5, 15; bawaan 1). | Konten tertutup overlay buram saat app di App Switcher. |
| FR-71 | 1 | P0 | Mode demo: akun palsu offline dengan halaman web lokal dan (Fase 2) gateway palsu yang meniru event `thinking`, `draft`, `message`, `idle`, serta kegagalan yang bisa dipicu (`auth`, 429, 5xx). | Seluruh alur switch, handoff, dan failover dapat diuji tanpa akun asli. |
| FR-72 | 1 | P1 | Log diagnostik lokal (OSLog, kategori per modul). Nilai cookie, token, dan isi pesan tidak pernah dicatat. Tombol "Salin diagnostik" menyalin ringkasan tersensor. | Audit grep pada log tidak menemukan `hatch_sess=` atau token. |
| FR-73 | 1 | P1 | Pengaturan: akun saat buka, batas warm, auto-lock, konfirmasi switch saat chat (Fase 2), mode/strategi (Fase 3). | Semua tersimpan di SwiftData `Settings`. |

---

## 8. Alur pengguna

Struktur navigasi: tab bar **Chat · Akun · Pengaturan**. Header setiap tab memuat avatar berwarna + label akun
aktif; avatar adalah pemicu switcher.

### 8.1 Pertama kali buka

1. Layar sambutan: "Tambah akun muse.ai" atau "Coba mode demo".
2. Tambah akun → isi label dan warna → **Login** membuka web view terisolasi ke `https://muse.ai/`.
3. Pengguna login lewat alur resmi. Saat `hatch_sess` terdeteksi, web view menutup sendiri, status `online`.
4. Masuk ke tab Chat dengan akun itu aktif. Tip satu kali: "Tahan avatar untuk pindah akun."

### 8.2 Pindah akun (gestur utama)

1. Tahan avatar di header (≥ 0,4 s) → haptic → sheet switcher naik dari bawah.
2. Sheet: daftar akun sesuai urutan; tiap baris: avatar, label, badge status, unread (Fase 2). Akun aktif
   diberi centang. Baris terakhir: "Tambah akun…" dan "Kelola akun".
3. Ketuk akun tujuan → sheet turun, header berganti warna dengan animasi 200 ms, konten akun tujuan tampil,
   toast "Sekarang: *Kerja*".
4. Di latar: pemeriksaan sesi akun tujuan. Bila `auth_needed`, banner "Sesi *Kerja* habis. Login ulang" muncul
   di atas konten, tidak memblokir.

### 8.3 Sesi kedaluwarsa

1. Badge akun berubah merah "Perlu login" di header dan switcher.
2. Ketuk badge atau banner → web view login dengan data store akun yang sama.
3. Setelah `hatch_sess` baru terdeteksi → kembali ke layar semula, status `online`, toast "Login *Kerja* diperbarui".

### 8.4 Hapus akun

1. Tab Akun → geser kiri pada akun → Hapus, atau detail akun → Hapus akun.
2. Dialog: "Hapus akun *Kerja*? Login, cookie, dan data lokal akun ini dihapus dari iPhone. Akun di muse.ai
   tidak berubah." Tombol destruktif bertuliskan "Hapus *Kerja*".
3. Bila akun yang dihapus sedang aktif, app berpindah ke akun berikutnya di urutan; bila tidak ada, ke layar sambutan.

### 8.5 Switch di tengah percakapan dengan handoff (Fase 2)

1. Pengguna sedang di chat akun A, tahan avatar, ketuk akun B.
2. Bila pengaturan "konfirmasi switch saat chat" aktif: sheet kecil "Lanjutkan percakapan ini di *B*? B akan
   menerima ringkasan percakapan yang belum ia lihat." Tombol: Lanjutkan di B · Buka chat B yang lain · Batal.
3. "Lanjutkan di B": thread lokal yang sama, akun aktif B. Pesan berikutnya dikirim ke B dengan konteks handoff.
   Baris catatan "Dialihkan ke Akun B" tampil di thread.

### 8.6 Wireframe teks (sheet switcher)

```
┌──────────────────────────────────────┐
│  Pindah akun                         │
│                                      │
│  ● Pribadi            online      ✓  │
│  ● Kerja              perlu login    │
│  ● Uji coba           cooldown 1m    │
│  ● Tim redaksi        online  (2)    │
│                                      │
│  + Tambah akun…                      │
│  ⚙ Kelola akun                       │
└──────────────────────────────────────┘
```

---

## 9. Kebutuhan non-fungsional

| Area | Kebutuhan |
|---|---|
| Target OS | Minimum iOS 17.0. Mac pengembangan (MacBook Pro 2017, macOS 13.7) maksimal menjalankan Xcode 15.2 dengan SDK iOS 17.2, jadi iOS 18 tidak bisa dijadikan minimum. Diuji pada iPhone 15 dengan iOS terbaru yang didukungnya. |
| Perangkat acuan | iPhone 15: A16 Bionic, 6 GB RAM, layar 6,1 inci, Face ID, Dynamic Island. Anggaran memori app dengan 3 web view warm: ≤ 350 MB; tanpa web view warm: ≤ 80 MB. Angka ini diverifikasi pada spike S3. |
| Performa | Cold launch sampai layar interaktif < 1,5 s. Switch warm < 300 ms, cold < 2 s. Animasi 60 fps (ProMotion tidak tersedia di iPhone 15). |
| Baterai | Fase 1 tidak ada koneksi latar. Fase 2: langganan event hanya untuk akun aktif saat foreground; akun lain memakai polling ringan. |
| Reliabilitas | Crash-free ≥ 99,5 %. Peringatan memori → hancurkan web view non-aktif, jangan pernah menghapus data. |
| Offline | Tampilkan status terakhir dan pesan "Tidak ada koneksi". Switch tetap berfungsi (konten dari cache web view). |
| Aksesibilitas | Dynamic Type sampai ukuran aksesibilitas, VoiceOver untuk switcher ("Akun Kerja, perlu login, ketuk dua kali untuk pindah"), kontras badge ≥ 4,5:1, tidak hanya warna (ada teks status). |
| Lokalisasi | Bahasa Indonesia utama, Inggris sekunder. String lewat String Catalog. |
| Privasi (App Store) | Privacy manifest: tidak ada tracking, tidak ada SDK pihak ketiga, data tidak meninggalkan perangkat kecuali ke muse.ai. |
| Kode | Swift 5.9 (Xcode 15.2), SwiftUI, tanpa dependensi pihak ketiga di Fase 1. Fase 2 menambah swift-protobuf. Logika inti di paket `MusePoolCore` dengan pemeriksaan otomatis (`scripts/check-core.sh`) yang berjalan tanpa Xcode; UI test untuk alur switch dan hapus menyusul saat Xcode tersedia. |

---

## 10. Arsitektur teknis

### 10.1 Pilihan arsitektur

| Opsi | Cara kerja | Kelebihan | Kekurangan | Keputusan |
|---|---|---|---|---|
| **C. Shell native + web view terisolasi per akun** | Tiap akun = `WKWebView` dengan `WKWebsiteDataStore(forIdentifier:)` memuat web app resmi muse.ai. Switcher, status, keamanan native. | Nol ketergantungan pada protokol tidak resmi; login resmi termasuk 2FA berjalan apa adanya; WebKit asli sehingga tidak ada masalah fingerprint TLS; cepat dibangun. | Tidak ada handoff transkrip dan Merge; UX isi chat adalah web; kontrol atas event terbatas. | **Fase 1 (MVP)** |
| **A. Klien gateway native (port muse-cli)** | Swift mengimplementasikan rantai auth HTTPS, WebSocket ke gateway VM, Noise-XX, protobuf, dan tabel rute muse-cli. | UI chat native, handoff, Merge/failover, approvals gabungan, badge unread. Paritas penuh dengan Muara. | Protokol diturunkan dari bundle web muse.ai (tidak resmi, bisa berubah); muse-cli meniru TLS Chrome, jadi `URLSession` mungkin ditolak; Noise + protobuf perlu usaha. | **Fase 2**, setelah spike S1 lolos |
| **B. Klien tipis ke Muara** | iPhone memanggil HTTP API + SSE Muara (`/api/muse`, `/api/chats/...`) di Mac/server rumah. Pool dikelola Muara. | Semua logika pool sudah ada; iOS hanya UI. | Butuh Muara menyala dan terjangkau dari luar (Tailscale/VPN); Muara saat ini hanya mendengar di `127.0.0.1`; bukan "aplikasi mandiri". | **P2 opsional** ("Muara remote"), lihat §14 |

### 10.2 Tumpukan teknologi

- **Bahasa dan UI:** Swift 5.9 (batas Xcode 15.2 di Mac pengembangan), SwiftUI, Observation (`@Observable`), `NavigationStack`, `TabView`. Pindah ke Swift 6 bila toolchain memungkinkan.
- **Persistensi:** satu file JSON (`pool.json`, Codable, tulis atomik + file protection) untuk `Account` dan `Settings`. Cukup untuk ≤ 10 akun, bisa diuji di macOS tanpa Xcode, dan tidak bergantung SwiftData. `Thread` (Fase 2) menyusul di file yang sama. Keychain Services untuk rahasia.
- **Web:** WebKit (`WKWebView`, `WKWebsiteDataStore(forIdentifier:)`, `WKHTTPCookieStore`, `WKNavigationDelegate`).
- **Keamanan:** LocalAuthentication (Face ID), CryptoKit (Fase 2: Curve25519, AES-GCM, SHA-256/HMAC untuk Noise).
- **Jaringan (Fase 2):** `URLSession` per akun, `URLSessionWebSocketTask`, swift-protobuf.
- **Sistem:** BackgroundTasks (`BGAppRefreshTask`), App Intents, WidgetKit, OSLog + signpost.
- **Uji:** Swift Testing, XCUITest, mode demo offline.

### 10.3 Modul (Swift Package dalam satu repo)

| Modul | Tanggung jawab | Fase |
|---|---|---|
| `MusePoolApp` | Entry point, tab, header, switcher, pengaturan, kunci Face ID. | 1 |
| `AccountPool` | Aktor `AccountPool`: daftar akun, akun aktif, urutan, status, kebijakan warm/LRU, `order()` untuk Merge. Semua mutasi lewat aktor ini. | 1 |
| `SecureStore` | Pembungkus Keychain per akun (`service = "id.musepool.cookie"`, `account = <UUID>`), aksesibilitas `kSecAttrAccessibleWhenUnlockedThisDeviceOnly`, tanpa sinkron iCloud. | 1 |
| `MuseWeb` | Pabrik `WKWebView` per akun, pengamat cookie, deteksi `hatch_sess`, pembatasan navigasi, suntik cookie untuk tempel, penghapusan data store. | 1 |
| `DemoKit` | Akun dan gateway palsu untuk uji dan review. | 1 |
| `MuseGateway` | Port muse-cli: auth chain, WebSocket + Noise-XX, framing protobuf, tabel rute, `call`, `subscribe`, wake VM, cache token. | 2 |
| `MuseChat` | Thread lokal, pemetaan `session_id`, `handoff()`, mesin giliran, failover dan cooldown. | 2–3 |
| `MusePoolIntents` / `MusePoolWidgets` | App Intents dan widget. | 3 |

### 10.4 Model data

Nama kolom mengikuti tabel `muse_accounts`, `muse_threads`, dan `settings` di Muara agar impor/ekspor lurus. Implementasi: `struct` Codable di paket `MusePoolCore`, disimpan sebagai `PoolSnapshot {version, accounts, settings}` dalam `pool.json`; decoding toleran (field yang hilang memakai nilai bawaan).

```swift
struct Account: Codable, Identifiable {
    var id: UUID
    var label: String
    var colorIndex: Int            // 0...7
    var order: Int
    var enabled: Bool              // tampil di switcher
    var priority: Int
    var source: AccountSource      // web | paste | demo | muara
    var demo: Bool
    var state: AccountState        // new | online | auth_needed | offline | cooldown | error
    var lastError: String
    var cooldownUntil: Date?
    var turns: Int
    var errors: Int
    var lastUsedAt: Date?
    var createdAt: Date
    var sessionExpiresAt: Date?    // dari cookie hatch_sess
    var vmId: String               // Fase 2
}

struct PoolSettings: Codable {
    var mode: PoolMode = .switchMode      // "switch" | "merge"
    var strategy: PoolStrategy = .priority // "priority" | "round_robin"
    var activeAccountId: UUID?
    var openWithAccountId: UUID?          // nil = akun terakhir dipakai
    var warmLimit: Int = 3                // 1...3
    var appLockEnabled: Bool = false
    var autoLockMinutes: Int = 1          // 0, 1, 5, 15
    var confirmSwitchInChat: Bool = true  // Fase 2
}
```

Rahasia **tidak** ada di `pool.json`. Keychain menyimpan string cookie per akun; token akses dan token gateway
(Fase 2) hanya di memori dengan masa hidup 15 menit, mengikuti muse-cli.

### 10.5 Isolasi sesi

1. `WKWebsiteDataStore(forIdentifier: account.id)` untuk setiap akun asli; `.nonPersistent()` hanya untuk demo.
2. `WKWebViewConfiguration` dibuat per akun, tidak pernah di-cache lintas akun; `websiteDataStore` di-set
   sebelum web view dibuat.
3. Deteksi login: `WKHTTPCookieStoreObserver.cookiesDidChange` → `getAllCookies` → cari `hatch_sess` untuk
   domain `muse.ai`/`.muse.ai` dengan nilai tidak kosong dan `expiresDate` di masa depan (atau nil untuk cookie sesi).
4. Tempel cookie: parse (tiga format) → `HTTPCookie(properties:)` dengan `.domain = ".muse.ai"`, `.path = "/"`,
   `.secure = true` → `setCookie` ke data store akun → pemeriksaan sesi.
5. Hapus akun: `WKWebsiteDataStore.remove(forIdentifier:)` → hapus item Keychain → hapus baris SwiftData →
   hapus folder cache `Application Support/accounts/<UUID>/`.
6. Fase 2: `URLSessionConfiguration.ephemeral` per akun, `httpCookieStorage = nil`, `urlCache = nil`, cookie
   dipasang manual di header `Cookie` per permintaan dari Keychain.

### 10.6 Mekanisme switch

- `AccountPool` (aktor) memegang `activeId`. View model `@Observable ActiveAccount` dipublikasikan ke UI.
- Bagian native (header, tab) berganti lewat state; bagian web lewat `WebContainer` yang menyimpan
  `[UUID: WKWebView]` dengan LRU dan `warmLimit`. Switch ke akun warm = ubah subview yang terlihat (tidak ada
  pemuatan). Switch ke akun cold = buat web view, tampilkan skeleton ≤ 2 s, muat `https://muse.ai/`.
- Setelah switch: `lastUsedAt` diperbarui, pemeriksaan sesi dijadwalkan di latar, signpost `switch.begin/end`.
- Peringatan memori: hancurkan web view non-aktif mulai yang paling lama tidak dipakai. Data store tidak disentuh.

### 10.7 Protokol muse.ai (Fase 2, dari muse-cli 0.3.33)

Rantai koneksi yang dipakai muse-cli, dan harus direplikasi klien native:

| Langkah | Panggilan | Catatan |
|---|---|---|
| 1 | `POST https://muse.ai/api/auth/check` dengan header `Cookie` | → `access_token`. Header lain yang dikirim muse-cli: `Origin: https://muse.ai`, `Referer: https://muse.ai/`, `Accept: application/json`. |
| 2 | `GET https://muse.ai/api/session` | → `vm_id`. Tanpa `vm_id` berarti VM sedang tidak tersedia (bukan masalah auth); coba lagi atau wake. |
| 3 | `POST https://muse.ai/api/hatch/token` dengan `Authorization: Bearer <access_token>`, body `{"vmAddress": "wss://<vm_id>.metaaivm.com/", "vmName": "<vm_id>"}` | → `token` gateway. |
| 4 | WebSocket `wss://hatch.metaaivm.com/v1/noise?vm_id=<vm_id>&auth_token=<token>&app_id=hatch-web` | Bila upgrade gagal dengan 502/503/504: `POST https://muse.ai/api/hatch/vm/wake` body `{"vm_id", "retry_count"}`, lalu ulangi dengan jeda 2 s dan 3 s, batas total 20 s. |
| 5 | Handshake `Noise_XX_25519_AESGCM_SHA256` sebagai initiator, kunci statis acak per koneksi | Dengan CryptoKit: `Curve25519.KeyAgreement`, `AES.GCM`, `SHA256`, HMAC untuk HKDF Noise. Tiga pesan handshake (kirim kosong, terima, kirim kosong). |
| 6 | Framing: `NoiseTransportFrame{chunk_id, chunk_index, total_chunks, payload}` membungkus `ServiceRequest{service, payload}`; payload = `ServiceFrame`/`ApplicationRequest` | Skema protobuf ada di `desc0.bin` dan `desc1.bin` milik muse-cli; buat kode Swift dengan `protoc --descriptor_set_in=desc0.bin:desc1.bin --swift_out=...`. `service` id: daemon 0, sentinel 1, vault 2, authd 3, ssh_access 4, yolk 5. |
| 7 | Tabel rute `routes.json` (method → `http`, `path`, `service`, `channel`, `maxResponseBytes`) | Disalin sebagai resource dan disematkan; versi dicatat. Metode yang dipakai: `identity`, `sessions.list`, `chat.history`, `chat.unread_count`, kirim pesan (lihat `m_send` di bridge), `egress.approvals`, `egress.approval.decide`. |
| 8 | Cache token akses dan gateway 15 menit; refetch saat ditolak | Sama dengan `tokens.json` muse-cli, tetapi hanya di memori. |

**Risiko yang menentukan kelayakan:** muse-cli memakai `curl_cffi` dengan `impersonate="chrome"` dan
User-Agent Chrome, yang menandakan gateway atau edge Meta mungkin memeriksa fingerprint TLS. Spike S1 menguji
apakah `URLSession` dari iPhone diterima pada langkah 1–4. Bila tidak, pilihan mitigasi berurutan: (a) jalankan
langkah 1–3 lewat `callAsyncJavaScript` di dalam web view akun (fetch dari konteks halaman muse.ai yang sudah
login) dan hanya WebSocket yang native; (b) seluruh Fase 2 ditunda dan Fase 1 tetap menjadi produk.

### 10.8 Mesin giliran, handoff, dan failover (Fase 2–3)

Mengikuti `muse_chat.rs` Muara:

1. Untuk tiap akun kandidat sesuai `order()`: status "menghubungkan *A*…"; `connect` bila belum online; simpan `vmId`, `identity`.
2. Cari `Thread(chatId, accountId)`. Belum ada → `new_chat` judul "MusePool · <judul>" dan `syncedMsgId = 0`.
   Ada → `open(session_id)`; `not_found` → buat baru.
3. `prior` = pesan thread lokal dengan id > `syncedMsgId`, peran `user`/`assistant`, tanpa balasan akun ini
   sendiri. Kirim `handoff(prior, text)`.
4. Langganan event **sebelum** `send`. Gagal sebelum terkirim → failover (Fase 3) dengan cooldown §7.7.
   Sudah terkirim → tidak pernah failover; baca event sampai `idle` (batas 15 menit): `draft` → streaming,
   `message` final → simpan baris `assistant {text, account, files, card}`.
5. Setelah selesai: `syncedMsgId` = id pesan terakhir, `turns + 1`, `lastUsedAt`.

### 10.9 Mode demo dan pengujian

- `DemoKit` menyediakan akun demo (halaman HTML lokal yang meniru layar muse.ai) dan, di Fase 2, gateway palsu
  dalam proses yang meniru `ready`, `connection`, `thinking`, `draft`, `message`, `idle`, `approvals`, dan
  kegagalan yang dipicu lewat teks perintah (`/fail auth`, `/fail 429`, `/fail 500`, `/fail timeout`), seperti
  mode `--demo` muse-cli dan akun demo Muara.
- Skenario uji wajib: isolasi (login A tidak memengaruhi B), switch warm/cold, hapus akun bersih, sesi
  kedaluwarsa → login ulang, handoff A→B→A, failover A gagal → B, tidak failover setelah terkirim, peringatan memori.
- Tidak ada uji yang menyentuh akun muse.ai asli di CI.

---

## 11. Keamanan dan privasi

| Ancaman | Mitigasi |
|---|---|
| iPhone hilang atau dipinjam | Kunci Face ID/passcode (FR-70), overlay buram di App Switcher, Keychain `WhenUnlockedThisDeviceOnly`. |
| Cookie bocor ke log, crash report, atau clipboard | Larangan mutlak mencatat nilai cookie/token (FR-72); tempel cookie membaca clipboard sekali lalu tidak menyimpannya; audit grep di CI. |
| Cookie ikut backup ke iCloud atau komputer | Item Keychain `ThisDeviceOnly`; data store WebKit tetap dalam sandbox app (ikut backup iOS standar). Ekspor hanya manual dan terenkripsi (Fase 3). |
| Halaman berbahaya di dalam web view | Pembatasan navigasi (FR-11); tautan eksternal ke Safari; JavaScript hanya di domain yang diizinkan; tidak ada `WKScriptMessageHandler` yang menerima perintah dari halaman selain pembacaan cookie internal. |
| Akun saling tercampur | Satu data store, satu konfigurasi, satu `URLSession`, satu item Keychain per akun; uji isolasi otomatis. |
| Protokol tidak resmi disalahgunakan atau berubah | `MuseGateway` di balik feature flag yang bisa dimatikan dari pengaturan; Fase 1 tetap berjalan tanpa modul itu. |
| Tindakan agen dobel saat failover | Tidak ada failover setelah pesan terkirim (FR-62), persis aturan Muara. |
| Data pengguna ke pihak ketiga | Tidak ada SDK analitik atau crash pihak ketiga; hanya MetricKit Apple. Lalu lintas hanya ke `muse.ai`, `*.metaaivm.com`, dan domain login resmi. |

---

## 12. Risiko dan mitigasi

| ID | Risiko | Dampak | Kemungkinan | Mitigasi |
|---|---|---|---|---|
| R1 | Gateway menolak `URLSession` karena fingerprint TLS bukan Chrome (muse-cli memakai impersonasi Chrome). | Fase 2 tidak jalan | Sedang | Spike S1 sebelum komitmen Fase 2; fallback auth lewat konteks web view (§10.7); Fase 1 tidak terdampak. |
| R2 | Protokol muse.ai berubah (diturunkan dari bundle web, bukan API publik). | Chat native rusak | Sedang–tinggi | Pin ke versi muse-cli, tabel rute sebagai resource yang bisa diperbarui, kill-switch ke web view. |
| R3 | Alur login di dalam `WKWebView` diblokir untuk penyedia tertentu (mis. Google menolak OAuth di web view tertanam). | Akun tertentu tidak bisa login in-app | Sedang | Uji di spike S2 untuk login Meta/Facebook/Instagram/email; tempel cookie (FR-12) sebagai jalur universal, seperti Muara. |
| R4 | Review App Store: 4.2 (aplikasi pembungkus web) dan ketergantungan pada layanan pihak ketiga. | Tidak lolos App Store | Sedang | Distribusi awal TestFlight internal atau sideload pengembang; Fase 2 menambah nilai native; keputusan distribusi di §14. |
| R5 | Memori 3 web view warm melebihi anggaran di iPhone 15. | Terminasi oleh jetsam | Rendah–sedang | Spike S3 mengukur; `warmLimit` adaptif (1–3) berdasarkan `os_proc_available_memory`; hancurkan saat peringatan. |
| R6 | Masa hidup `hatch_sess` tidak diketahui dan bisa pendek. | Sering login ulang | Sedang | Tampilkan kedaluwarsa (FR-43), login ulang tanpa kehilangan data (FR-42), pemeriksaan saat foreground. |
| R7 | Ketentuan layanan Meta tentang banyak akun atau akses di luar wilayah rilis. | Akun dibatasi oleh Meta | Di luar kendali | Non-tujuan §4: app tidak membuat akun dan tidak menyamarkan klien; dicatat di layar sambutan bahwa akun adalah tanggung jawab pengguna. |
| R8 | Handoff ganda atau konteks bocor ke akun yang tidak diinginkan. | Privasi lintas akun | Rendah | Konfirmasi switch saat chat (FR-73), `syncedMsgId` per akun, konteks dipotong 6.000 karakter. |

---

## 13. Rencana rilis dan milestone

Perkiraan untuk satu insinyur iOS penuh waktu; angka adalah estimasi, bukan komitmen.

| Fase | Durasi | Isi | Gate keluar |
|---|---|---|---|
| **0. Spike** | 1–2 minggu | S1: `URLSession` vs langkah auth 1–4 dari iPhone. S2: alur login muse.ai di `WKWebView` terisolasi (Meta, email, 2FA). S3: memori 1/2/3 web view warm di iPhone 15. S4: `protoc --descriptor_set_in` dari `desc0.bin`/`desc1.bin` menghasilkan Swift yang terkompilasi. | Laporan singkat per spike dengan angka; keputusan Go/No-Go Fase 2. |
| **1. MVP** | 4–6 minggu | FR-01…06, FR-10…13, FR-20…25, FR-30…32, FR-40…43, FR-70…73. Mode demo. TestFlight internal. | Semua P0 Fase 1 lolos; uji isolasi otomatis hijau; crash-free ≥ 99,5 % selama 2 minggu TestFlight. |
| **2. Chat native + handoff** | 6–8 minggu | `MuseGateway`, FR-33, FR-44, FR-50…54. Feature flag "Chat native" bawaan mati, dinyalakan per pengguna. | Handoff A→B→A lolos di demo dan 1 pasang akun asli; tidak ada regresi Fase 1. |
| **3. Merge, widget, impor** | 3–4 minggu | FR-60…63, FR-26, FR-14. | Skenario failover lolos; impor dari Muara bolak-balik tanpa kehilangan field. |

Definition of Done per fase: kode di-review, unit dan UI test hijau, tidak ada nilai rahasia di log, catatan
rilis ditulis, dan PRD ini diperbarui bila ada penyimpangan.

---

## 14. Pertanyaan terbuka

- [x] **Distribusi:** diputuskan 23 Des 2026: hanya pemakaian pribadi, dipasang langsung dari Xcode ke iPhone (Apple ID pribadi). Risiko R4 (App Store) gugur. Lihat README untuk jalur pemasangan per versi iOS.
- [ ] **Go/No-Go Fase 2** menunggu hasil spike S1. Bila ditolak, apakah fallback auth via web view (§10.7 a) layak diterima, atau Fase 1 menjadi produk final?
- [ ] **Handoff di Fase 1:** perlukah versi sementara dengan menyuntik teks konteks ke composer web muse.ai lewat JavaScript, atau tunggu Fase 2?
- [ ] **"Muara remote":** apakah mode iOS sebagai klien Muara (opsi B) diinginkan sebagai tambahan? Ini butuh Muara mendengar di luar `127.0.0.1` dan autentikasi.
- [ ] **Jumlah akun realistis** (2–3 atau sampai 10)? Menentukan `warmLimit` bawaan dan desain sheet (daftar vs grid).
- [ ] **Sinkron daftar akun antar perangkat** lewat iCloud Keychain: bawaan mati. Perlu opsi?
- [ ] **Nama produk:** "MusePool" dipakai sementara di dokumen ini.

---

## 15. Lampiran

### A. Referensi lokal

| Sumber | Lokasi | Dipakai untuk |
|---|---|---|
| Kontrak pool muse.ai di Muara | `~/Workdspaces/AI/muara/docs/tasks/KONTRAK.md` | Nama status, skema `muse_accounts`/`muse_threads`, protokol bridge, aturan keamanan |
| Brief router (handoff, order, cooldown) | `~/Workdspaces/AI/muara/docs/tasks/muse-router.md` | §7.6, §7.7, §10.8 |
| Brief login (format tempel cookie) | `~/Workdspaces/AI/muara/docs/tasks/muse-login.md` | FR-12 |
| Gateway muse-cli (auth, WebSocket, Noise, protobuf) | `~/.local/share/uv/tools/muse-cli/lib/python3.11/site-packages/muse_cli/gateway.py` | §10.7 |
| Bridge muse-cli (metode, event) | `.../muse_cli/bridge.py` | FR-50, FR-53 |
| Skema protobuf dan tabel rute | `.../muse_cli/desc0.bin`, `desc1.bin`, `routes.json` | §10.7 langkah 6–7 |

### B. Sumber eksternal

- Meta, "Introducing Muse": <https://about.fb.com/news/2026/09/introducing-muse-personal-ai-agent/>
- App Store, "Muse from Meta" (iOS 18+): <https://apps.apple.com/app/6760173601>
- Axios, "Meta debuts Muse": <https://axios.com/2026/09/08/meta-debuts-muse-personal-ai-agent>
- muse-cli (MIT): <https://github.com/nikships/muse-cli>
- Apple, `WKWebsiteDataStore(forIdentifier:)` (iOS 17+): dokumentasi WebKit di developer.apple.com

### C. Glosarium

| Istilah | Arti |
|---|---|
| Account pool | Kumpulan akun muse.ai yang dikelola satu aplikasi. |
| Switch | Mode satu akun aktif; pindah akun manual, dengan handoff transkrip di Fase 2. |
| Merge | Mode akun dipilih otomatis (priority/round-robin) dengan failover sebelum pesan terkirim. |
| Handoff | Potongan transkrip yang belum dilihat akun tujuan, dikirim sebagai konteks pada pesan pertama ke akun itu. |
| Cooldown | Jeda saat sebuah akun tidak dipakai setelah gagal; lamanya tergantung jenis kegagalan. |
| `hatch_sess` | Cookie sesi muse.ai yang menjadi dasar semua autentikasi. |
| Warm / cold | Web view akun yang sudah hidup di memori / yang harus dibuat dan dimuat saat dibutuhkan. |
| Data store | `WKWebsiteDataStore` WebKit: cookie, cache, storage, satu per akun. |

---

## 16. Status implementasi

| Tanggal | Status |
|---|---|
| 23 Des 2026 (malam) | **Fase 2 dan 3 ditulis lengkap.** `MusePoolCore` kini memuat port protokol gateway muse-cli 0.3.33 (Noise_XX_25519_AESGCM_SHA256 via CryptoKit, codec protobuf wire buatan sendiri untuk 9 pesan `hatch.noise`/`ingress_rev_proxy`, tabel rute `routes.json`, rantai token HTTPS, sesi gateway dengan reassembly chunk dan korelasi stream, klien gateway dengan retry 502/503/504 + wake VM), model chat/persetujuan, hand-over format Muara, router Switch/Merge + cooldown, thread store, mesin giliran dengan failover hanya sebelum kirim, bundle ekspor terenkripsi (PBKDF2-HMAC-SHA256 310k iterasi + AES-GCM), snapshot widget. 241 pemeriksaan otomatis lolos di macOS, termasuk interop handshake/transport dengan library `noise` Python milik muse-cli (kedua arah) dan interop protobuf dengan deskriptor asli, serta ujung ke ujung mesin giliran → VM palsu. App: `ChatModel`, chat native, persetujuan gabungan, impor bundle, pengaturan mode/strategi/chat native, App Intents + App Shortcuts, widget WidgetKit (App Group), skema URL `musepool://`. Alat Mac `scripts/export-from-muara.sh` teruji dengan fixture. **Belum:** kompilasi UI (Xcode belum ada), koneksi ke muse.ai sungguhan (risiko R1 sidik jari TLS masih terbuka), FR-54 badge unread latar. |
| 23 Des 2026 | Fase 1 ditulis lengkap di `~/Workdspaces/AI/muse-ios` (lihat README). Paket `MusePoolCore` lolos 78 pemeriksaan otomatis di macOS. Kode app (SwiftUI/WebKit) belum dikompilasi karena Xcode belum terpasang di Mac pengembangan; langkah pemasangan Xcode 15.2 ada di README. Keputusan: minimum iOS 17.0, Swift 5.9, persistensi JSON. |
