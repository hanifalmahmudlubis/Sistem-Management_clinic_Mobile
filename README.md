# KlinikKu

Aplikasi janji temu klinik untuk **masyarakat Kota Medan**: cari klinik dan dokter, lihat slot kosong, buat janji, pantau antrean
langsung, terima hasil pemeriksaan, dan bayar di klinik. Klinik mendaftar sendiri lalu diperiksa admin sebelum bisa menerima pasien.
Seluruh sistem berjalan tanpa biaya bulanan (Flutter + Supabase paket gratis).

> Status: v3 (branch `development`), belum dirilis. Aplikasi ini **tidak tersertifikasi** sebagai sistem elektronik kesehatan
> (lihat "Batasan yang diterima" dan `docs/SETUP.md`, bagian daftar sebelum rilis).

## Fitur per peran

| Peran | Cara masuk | Yang bisa dilakukan |
|---|---|---|
| **Tamu** | tanpa login | cari dan filter klinik (kecamatan, spesialis, buka hari ini), lihat dokter, slot kosong, ulasan, direktori klinik "Belum bergabung" |
| **User (pasien)** | Google atau kode 6 angka lewat email, tanpa password | buat, ubah jadwal, dan batalkan janji; kode booking + QR; antrean langsung; rekam medis dan resep (PDF); tagihan; profil kesehatan; favorit; ulasan; laporan; pengingat lokal; kode pasien; hapus akun |
| **Klinik** | email + password (min. 12) + authenticator, setelah disetujui admin | pendaftaran dan verifikasi, dokter dan undangan, jadwal dan cuti, check-in (ketik/pindai), pasien datang langsung, kalender, layanan dan tarif, tagihan, balas ulasan, laporan + CSV |
| **Dokter** | undangan klinik, email + password + authenticator | antrean hari ini (panggil, lewati), data pasien pada janjinya, rekam medis SOAP + resep, catatan tambahan, arsip |
| **Admin** | skrip SQL oleh pemilik proyek, password + authenticator | antrean pemeriksaan klinik/dokter/usulan perubahan (empat centang wajib), bekukan/aktifkan, laporan pengguna, sembunyikan ulasan, log tindakan |

Aturan akses dijaga **di database** (RLS, default tolak), bukan hanya di layar. Klinik dan admin tidak membaca rekam medis
atau keluhan pasien; dibuktikan tes database dan tes alur lengkap. Jaminan ini bergantung pada admin yang memastikan identitas
dan email dokter lewat telepon sebelum menyetujui dokter (lihat "Batasan yang diterima"; DB tidak memaksakannya).

## Tampilan

Hijau hutan, putih, dan oranye dengan font Plus Jakarta Sans. Tiket antrean adalah elemen utamanya. Rincian ada di [docs/DESIGN_SYSTEM.md](docs/DESIGN_SYSTEM.md).

| Beranda (tamu) | Beranda (masuk, tiket) | Detail klinik |
|---|---|---|
| <img src="docs/screenshots/beranda-tamu.png" width="240" alt="Beranda dengan header, grid spesialis, dan banner"> | <img src="docs/screenshots/beranda-masuk.png" width="240" alt="Beranda dengan tiket janji berikutnya"> | <img src="docs/screenshots/klinik.png" width="240" alt="Detail klinik"> |

| Detail janji | Pencarian | Mode gelap |
|---|---|---|
| <img src="docs/screenshots/janji-tiket.png" width="240" alt="Detail janji dengan tiket antrean"> | <img src="docs/screenshots/pencarian.png" width="240" alt="Hasil pencarian klinik"> | <img src="docs/screenshots/beranda-gelap.png" width="240" alt="Beranda mode gelap"> |

Membuat ulang: `KLINIKKU_SCREENSHOTS=1 flutter test --tags screenshots --update-goldens test/screenshots`.

## Teknologi

Flutter 3.47 / Dart 3.9 (`provider`, `go_router`, `intl`), Supabase (PostgreSQL + RLS + Auth + Realtime, migrasi di
`supabase/migrations`), `flutter_local_notifications` (pengingat), `mobile_scanner`, `qr_flutter`, `pdf`/`printing`, `share_plus`,
`google_sign_in`. Tanpa Firebase, tanpa server sendiri, tanpa Edge Functions, tanpa Storage. Target utama Android; web dipakai
klinik dan admin di komputer. Kode iOS ada tetapi tidak diuji.

## 1. Menjalankan pertama kali (lokal)

Semua langkah di bawah berjalan di komputer sendiri, gratis, tanpa akun Supabase sungguhan.

**Prasyarat** (pasang sekali): Flutter SDK, Docker Desktop, Node.js 22, Git. Untuk build Android: Java 17 dan Android SDK 37.
Di HP: aplikasi authenticator seperti Google Authenticator atau Microsoft Authenticator (untuk akun klinik, dokter, admin).

1. **Nyalakan Docker Desktop** dan tunggu sampai statusnya *running*.
2. **Ambil kode dan pindah ke branch `development`:**
   ```bash
   git clone https://github.com/hanifalmahmudlubis/Sistem-Management_clinic_Mobile.git
   cd Sistem-Management_clinic_Mobile
   git checkout development
   ```
3. **Nyalakan Supabase lokal.** Pertama kali akan mengunduh image Docker (sekitar 3–4 GB, beberapa menit). Perintah ini sekaligus
   membuat semua tabel dari `supabase/migrations` dan mengisi data contoh dari `supabase/seed.sql`.
   ```bash
   npx supabase@3.5.0 start
   ```
4. **Lihat kunci lokal:**
   ```bash
   npx supabase@3.5.0 status
   ```
   Catat nilai `ANON_KEY` (kunci publik lokal). **Jangan** memakai `SERVICE_ROLE_KEY` atau `SECRET_KEY` di aplikasi.
5. **Buat berkas konfigurasi lokal** dari contoh, lalu isi `SUPABASE_ANON_KEY` dengan nilai dari langkah 4:
   ```bash
   cp config/example.json config/local.json          # Git Bash / macOS / Linux
   Copy-Item config\example.json config\local.json   # PowerShell
   ```
   Isi `SUPABASE_URL` sesuai tempat aplikasi berjalan:

   | Aplikasi dijalankan di | `SUPABASE_URL` |
   |---|---|
   | Emulator Android | `http://10.0.2.2:54321` (bawaan contoh) |
   | Chrome (web) atau Windows | `http://127.0.0.1:54321` |
   | HP Android lewat kabel USB | `http://127.0.0.1:54321`, lalu jalankan `adb reverse tcp:54321 tcp:54321` |

   `config/local.json` tidak ikut ter-commit. `GOOGLE_WEB_CLIENT_ID` boleh kosong; tombol Google akan disembunyikan.
6. **Unduh paket Flutter lalu jalankan aplikasi:**
   ```bash
   flutter pub get
   flutter run --dart-define-from-file=config/local.json              # emulator atau HP yang tersambung
   flutter run -d chrome --dart-define-from-file=config/local.json    # di browser
   ```
7. **Masuk dengan akun contoh** (lihat bagian 3).

Alamat penting saat Supabase lokal menyala:

| Alamat | Isi |
|---|---|
| http://127.0.0.1:54324 | **Kotak surat uji (Mailpit):** semua email kode login dan kode verifikasi lokal muncul di sini |
| http://127.0.0.1:54323 | **Supabase Studio:** lihat isi tabel, jalankan SQL |

## 2. Menjalankan selanjutnya (sehari-hari)

```bash
# 1. Nyalakan Docker Desktop, lalu:
npx supabase@3.5.0 start
# 2. Jalankan aplikasi (perintah yang sama seperti langkah 6 di atas):
flutter run --dart-define-from-file=config/local.json
# 3. Selesai bekerja (opsional, menghemat memori; data tetap tersimpan):
npx supabase@3.5.0 stop
```

Perintah lain yang sering dipakai:

| Kebutuhan | Perintah |
|---|---|
| Ambil perubahan terbaru dari GitHub | `git pull` lalu `flutter pub get` |
| Ada migrasi baru atau data ingin dikembalikan ke kondisi awal | `npx supabase@3.5.0 db reset` (menghapus semua data lokal, lalu mengisi ulang data contoh; authenticator akun contoh juga terhapus) |
| Lihat kunci lokal lagi | `npx supabase@3.5.0 status` |
| Hot reload saat aplikasi berjalan | tekan `r` di terminal (`R` untuk restart penuh) |

Bila `supabase start` gagal karena port 54321–54324 sudah dipakai atau dipesan Windows, buka PowerShell **sebagai Administrator**
dan jalankan `net stop winnat` lalu `net start winnat` (atau nyalakan ulang komputer), lalu ulangi `supabase start`.

## 3. Akun contoh dan password

Hanya ada di database **lokal** setelah `supabase start` atau `db reset`. Semua orang, klinik, dan nomor izin **fiktif**.
Password semua akun: **`KlinikKu-Lokal-2026`**. Jangan pernah memasang data contoh ini ke Supabase sungguhan.

> **Penting:** alamat `@gmail.com` di bawah ini **tidak mengirim email ke Gmail sungguhan**. Akun ini hanya ada di database
> lokal, jadi kode login muncul di kotak surat uji **http://127.0.0.1:54324** (Mailpit), bukan di inbox Gmail. Login dengan
> email Gmail yang asli di HP tidak akan berhasil di sini.

| Email | Peran | Keterangan |
|---|---|---|
| `pasien1@gmail.com` … `pasien10@gmail.com` | Pasien (10 akun) | Masuk lewat **kode email**, bukan password |
| `klinik1@gmail.com` … `klinik10@gmail.com` | Klinik (10 akun) | `klinikN` mengelola klinik contoh ke-N (sudah disetujui) |
| `dokter1@gmail.com` … `dokter10@gmail.com` | Dokter (10 akun) | `dokterN` praktik di klinik ke-N (sudah disetujui, punya jadwal) |
| `admin1@gmail.com` | Admin (1 akun) | Panel admin di tab Akun > **Panel admin** |

**Cara masuk sebagai pasien:**
1. Tekan **Masuk**, isi email (misalnya `pasien1@gmail.com`), tekan **Kirim kode ke email**.
2. Buka http://127.0.0.1:54324, buka email terbaru, salin kode 6 angka.
3. Masukkan kode di aplikasi.

**Cara masuk sebagai klinik, dokter, atau admin:**
1. Tekan **Masuk** > **Saya klinik, dokter, atau admin**, isi email dan password `KlinikKu-Lokal-2026`.
2. Login pertama: aplikasi menampilkan QR. Pindai dengan aplikasi authenticator di HP, lalu masukkan 6 angka yang muncul.
3. Login berikutnya: cukup email, password, lalu kode dari authenticator.

`db reset` menghapus pendaftaran authenticator, jadi setelah reset langkah 2 diulang (hapus entri lama di aplikasi authenticator).

## 4. Menambah akun baru

Cara di bawah memakai alur aplikasi yang sama seperti nanti di versi online. Di lokal, semua email verifikasi masuk ke
http://127.0.0.1:54324, jadi email boleh fiktif (misalnya `pasien11@gmail.com`).

**Pasien**
1. Tekan **Masuk**, isi email baru, tekan **Kirim kode ke email**, lalu masukkan kodenya.
2. Lengkapi nama, nomor HP, dan persetujuan data. Akun pasien langsung jadi; tidak perlu persetujuan admin.

**Klinik** (butuh persetujuan admin)
1. Tekan **Masuk** > **Saya klinik, dokter, atau admin** > **Daftarkan klinik**. Isi email dan password minimal 12 karakter.
2. Masukkan kode verifikasi dari kotak surat uji, lalu masuk lagi dengan email dan password.
3. Daftarkan authenticator (pindai QR).
4. Di layar **Klinik saya**, tekan **Daftarkan klinik**, isi formulir 3 langkah (Data klinik; Izin dan penanggung jawab; Kontak
   dan pernyataan), lalu **Kirim pengajuan**.
5. Masuk sebagai `admin1@gmail.com`, buka **Panel admin** > antrean pemeriksaan, centang empat pemeriksaan, isi sumber nomor
   telepon, lalu **Setujui**. Setelah itu klinik muncul untuk pasien.

**Dokter** (diundang klinik, lalu disetujui admin)
1. Masuk sebagai klinik, buka **Kelola dokter** > **Tambah dokter**. Isi nama, spesialisasi, SIP, dan **email dokter**. Atur
   jadwal praktiknya lewat tombol **Jadwal**.
2. Tekan **Kode undangan** pada dokter itu (berlaku 7 hari, sekali pakai), lalu **Salin** dan berikan ke dokternya.
3. Dokter mendaftar lewat **Daftarkan klinik** di halaman mitra **dengan email yang sama persis** (tombolnya sama untuk semua
   mitra), memverifikasi email, mendaftarkan authenticator, lalu membuka tab **Akun** > **Saya dokter** dan memasukkan kode undangan.
4. Admin membuka dokter itu di Panel admin, menelepon dokternya untuk mengonfirmasi email, mencentang konfirmasi, lalu **Setujui**.

**Admin** (hanya pemilik proyek)
Admin tidak bisa dibuat dari aplikasi. Daftar dulu sebagai mitra (langkah 1–3 bagian Klinik, tanpa mendaftarkan klinik), lalu
jalankan `supabase/snippets/make_admin.sql` setelah mengganti `GANTI_DENGAN_EMAIL_ANDA` dengan email akun itu:
* **Lokal:** buka Studio http://127.0.0.1:54323 > SQL Editor, tempel isi berkas, jalankan.
* **Online:** Supabase Dashboard > SQL Editor (lihat `docs/SETUP.md` bagian 7).

Satu akun hanya bisa punya satu peran: akun yang sudah dipakai sebagai pasien tidak bisa menjadi klinik, dokter, atau admin.
Pakai email lain untuk tiap peran.

**Menambah akun contoh permanen di `seed.sql`** tidak disarankan: tes `supabase/tests/00_0_seed.test.sql` memastikan jumlahnya
tepat 10 pasien, 10 klinik, 10 dokter, dan 1 admin. Bila tetap diubah, perbarui tes itu juga, lalu `npx supabase@3.5.0 db reset`.

## Memasang online

Memasang ke proyek Supabase sungguhan, login Google, SMTP, admin pertama, backup, dan rilis APK: **`docs/SETUP.md`**.

## Menjalankan tes

```bash
flutter analyze
flutter test --exclude-tags integration      # unit + widget (memakai fake, tanpa Docker)
npx supabase@3.5.0 start                     # stack lokal harus menyala untuk dua baris berikut
flutter test --tags integration              # terhadap Supabase lokal; butuh Docker (memakai `docker exec` ke psql)
npx supabase@3.5.0 test db                   # pgTAP: matriks akses, CRUD per peran, booking, antrean, tagihan, hapus akun
node --test "tool/*.test.mjs"                # tes skrip impor OSM (perintah ini yang berjalan di Node 22)
flutter build apk --release                  # APK (bertanda tangan debug bila android/key.properties tidak ada; lihat docs/SETUP.md)
flutter build web --release
```

Tes integrasi memakai password acak per eksekusi dan membersihkan akun serta baris log yang dibuatnya. Tes alur lengkap:
`test/integration/full_flow_test.dart` (klinik daftar sampai klinik dibekukan; di setiap tahap klinik dan admin membaca nol rekam medis).
Peta fitur per peran dan tes yang membuktikannya: [`docs/TEST_MATRIX.md`](docs/TEST_MATRIX.md).

## Struktur proyek

```
lib/
  core/        tema, widget bersama, WIB, validasi, pengingat, CSV, logika murni
  data/        repositori per peran (abstrak + Supabase); satu-satunya tempat yang bicara ke database
  models/      model data
  state/       sesi (tamu, perlu profil, perlu MFA, siap) dan pilihan sementara
  features/    layar per area: auth, browse, booking, visits, history, account, clinic, doctor, admin
  router.dart  go_router + gerbang peran dan aal2
supabase/
  migrations/  skema, RLS, fungsi (berurutan; jangan diedit setelah di-push)
  tests/       pgTAP
  seed.sql     data contoh LOKAL saja (berpenjaga)
  snippets/    make_admin.sql (manual, bukan migrasi)
  templates/   template email Auth (kode 6 angka)
tool/          import_osm.mjs (impor direktori klinik dari OpenStreetMap, sekali jalan)
test/          unit, widget, fakes, integration
docs/          PRD, ARCHITECTURE, DESIGN_SYSTEM, PRIVACY, SETUP, SPESIFIKASI dan RENCANA_PENGERJAAN
```

Impor direktori: `node tool/import_osm.mjs [keluaran.sql]` memanggil Overpass sekali dan menulis SQL migrasi; aplikasi tidak pernah
memanggil Overpass. Data © kontributor OpenStreetMap (ODbL).

## Batasan yang diterima

Daftar jujur; sebagian besar keputusan sadar demi gratis dan sederhana.

**Privasi dan keamanan**
* Pemilik proyek Supabase secara teknis bisa membuka seluruh database, termasuk rekam medis. Tidak ada enkripsi ujung ke ujung.
* **Email dokter dipilih klinik.** Klinik mengetik email dokter saat menambah dokter; undangan hanya cocok dengan email itu, dan
  pemeriksaan admin mencocokkan nama dan SIP saja. Klinik yang mengundang nama dan SIP dokter sungguhan dengan email yang ia
  kendalikan, lalu disetujui admin, bisa membaca keluhan, data kesehatan, dan rekam medis pasien dokter itu. Satu-satunya
  pencegahnya adalah langkah admin: **menelepon dokter dan mengonfirmasi emailnya** sebelum menyetujui. Layar admin mewajibkan
  centang konfirmasi itu, tetapi itu penjaga di layar saja; database tidak memeriksanya.
* **Penyalahgunaan kode email (OTP).** Masuk pasien lewat kode email memakai `shouldCreateUser: true` tanpa CAPTCHA. Batas email
  Auth berlaku untuk seluruh proyek (30/jam dengan SMTP sendiri bila mengikuti dokumentasi Supabase; angka ini belum terverifikasi
  dari halaman resmi) ditambah kuota harian penyedia SMTP, sehingga satu skrip bisa menghabiskannya dan memblokir login email semua
  pasien. **Tidak dimitigasi di kode v3.** Mitigasi di dashboard: naikkan batas email Auth, aktifkan CAPTCHA Supabase (Cloudflare
  Turnstile didukung; halaman resmi menyebutnya, tetapi gratis atau tidaknya dan cakupannya untuk login kode belum terverifikasi),
  dan arahkan pasien ke login Google sebagai cadangan. Lihat `docs/SETUP.md`, daftar go-live.
* Klinik bisa membaca rekam medis bila kunjungan langsung ditautkan ke akun pasien yang mereka kendalikan lewat kode pasien.
* Nama pengulas disamarkan, tetapi klinik bisa mempersempit ulasan ke pasien yang datang pada hari yang sama.
* Penghapusan akun: rekam medis tetap pada dokter penulis; log login platform dan cadangan platform bisa tetap menyimpan jejak;
  teks bebas klinik (alasan batal, nama baris tagihan) tidak dibersihkan. Akun mitra tidak bisa dihapus dari aplikasi.
  Rincian di `docs/PRIVACY.md`.
* Tidak ada pemeriksaan otomatis terhadap izin klinik; verifikasi dilakukan admin secara manual (empat centang). Tidak ada jaminan nol klinik palsu.
* Aplikasi **bukan** sistem elektronik kesehatan tersertifikasi (Permenkes 24/2022) dan belum ditinjau konsultan hukum UU PDP.

**Operasional**
* Paket gratis Supabase: proyek dijeda setelah 1 minggu tanpa aktivitas, tidak ada backup otomatis (backup manual di `docs/SETUP.md`),
  pengirim email bawaan hanya untuk anggota tim (2 email/jam) sehingga SMTP sendiri wajib.
* Pengingat janji adalah notifikasi lokal; tidak ada push dari server. Pembatalan oleh klinik/admin baru terlihat saat aplikasi
  dibuka. `LocalReminderScheduler` asli belum pernah dijalankan di perangkat nyata (hanya logikanya diuji); lakukan uji di perangkat
  (daftar di `docs/SETUP.md`).
* Reset authenticator yang hilang dilakukan manual oleh pemilik proyek lewat dashboard.
* Tidak ada UI admin untuk menyembunyikan entri direktori (fungsi dan SQL manual ada, lihat `docs/PRIVACY.md`). Cuti dokter hanya bisa ditambah, tidak dihapus.
* Status "aktif" dokter di layar disimpulkan dari baris klinik yang terbaca; bila izin klinik kedaluwarsa, layar bisa menampilkan
  "belum aktif" padahal server masih mengizinkan menyelesaikan kunjungan.
* Item tagihan teks bebas tidak dipaksa cocok dengan daftar tarif oleh database; layar mengisi dari daftar layanan dan tarif dokter.
* PDF resep memakai font Helvetica bawaan: huruf non-Latin tampil sebagai kotak.
* Booking dibatasi 14 hari di layar (server menerima 30). Ekspor CSV di web/desktop belum dicoba; pengingat dan pemindai QR belum diuji di perangkat nyata.
* Jejak data di riwayat git lama memuat konfigurasi Firebase v2; nonaktifkan proyek Firebase lama (`docs/SETUP.md`).

## Lisensi dan data

Data direktori klinik dari OpenStreetMap, lisensi ODbL. Semua data contoh (`seed.sql`, tes) fiktif.
