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

Tangkapan layar belum disertakan: tangkapan v2 lama dihapus karena menampilkan antarmuka yang sudah tidak ada.

## Teknologi

Flutter 3.47 / Dart 3.9 (`provider`, `go_router`, `intl`), Supabase (PostgreSQL + RLS + Auth + Realtime, migrasi di
`supabase/migrations`), `flutter_local_notifications` (pengingat), `mobile_scanner`, `qr_flutter`, `pdf`/`printing`, `share_plus`,
`google_sign_in`. Tanpa Firebase, tanpa server sendiri, tanpa Edge Functions, tanpa Storage. Target utama Android; web dipakai
klinik dan admin di komputer. Kode iOS ada tetapi tidak diuji.

## Mulai cepat (lokal)

Prasyarat: Flutter SDK, Docker Desktop, Node 22 (untuk CLI Supabase dan skrip impor), Java 17 + Android SDK 37 untuk build Android.

```bash
npx supabase@3.5.0 start                 # database, Auth, Realtime, dan kotak surat uji lokal (Docker)
npx supabase@3.5.0 status                # tampilkan URL dan anon key lokal
cp config/example.json config/local.json # isi SUPABASE_ANON_KEY dari status; config/local.json tidak di-commit
flutter pub get
flutter run --dart-define-from-file=config/local.json
```

Untuk emulator Android, `SUPABASE_URL` = `http://10.0.2.2:54321` (bawaan contoh); untuk web/desktop pakai `http://127.0.0.1:54321`.
Email kode login lokal muncul di kotak surat uji http://127.0.0.1:54324. `npx supabase@3.5.0 db reset` mengisi data contoh dari
`supabase/seed.sql` (baca peringatan di berkas itu: hanya untuk lokal).

Akun contoh, password semuanya `KlinikKu-Lokal-2026`. Semua data fiktif; 10 klinik dan 10 dokter sudah disetujui:

| Akun | Peran | Cara masuk di aplikasi |
|---|---|---|
| `pasien1@contoh.test` ... `pasien10@contoh.test` | pasien | kode email (lihat kotak surat uji), tanpa password |
| `klinik1@contoh.test` ... `klinik10@contoh.test` | klinik ke-N | email + password, lalu authenticator |
| `dokter1@contoh.test` ... `dokter10@contoh.test` | dokter di klinik ke-N | email + password, lalu authenticator |
| `admin@contoh.test` | admin | email + password, lalu authenticator |

Akun klinik, dokter, dan admin belum punya authenticator: pada login pertama aplikasi meminta pendaftaran TOTP (pindai QR
dengan Google Authenticator atau sejenis). `db reset` menghapus pendaftaran itu.

Memasang ke proyek Supabase sungguhan, Google, SMTP, admin pertama, backup, dan rilis: **`docs/SETUP.md`**.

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
