# Panduan setup KlinikKu v3 (proyek sungguhan, gratis)

Panduan ini untuk **pemilik proyek**. Pengembangan lokal (Docker) ada di README; semua langkah di bawah dikerjakan di akhir, saat aplikasi mau
dipakai orang sungguhan. Semuanya memakai paket gratis.

Tanda kejujuran: tiap perintah ditandai **[dijalankan]** bila sudah dicoba pada stack lokal saat panduan ini ditulis, atau **[belum dijalankan]**
bila hanya mengikuti dokumentasi resmi (butuh akun Anda). Fakta paket diverifikasi dari halaman resmi pada 11 Desember 2026; yang tidak bisa
diverifikasi ditulis "belum terverifikasi". Nama menu dashboard sering berubah; cari nama yang mirip.

## 1. Gambaran batas paket gratis Supabase

Menurut https://supabase.com/pricing dan https://supabase.com/docs/guides/platform/free-project-pausing:

| Hal | Paket gratis |
|---|---|
| Database | 500 MB per proyek |
| User aktif/bulan | 50.000 |
| Realtime | 200 koneksi serentak, 2 juta pesan/bulan |
| Storage / egress | 1 GB file (tidak dipakai KlinikKu) / 5 GB egress |
| Jeda otomatis | proyek dijeda bila aktivitas database rendah selama 7 hari; email peringatan sekitar seminggu sebelumnya |
| Backup otomatis | **tidak ada** (lihat bagian 9) |
| Proyek aktif | maksimal 2 per akun |
| SMTP sendiri | boleh |
| Wajib kartu kredit | **belum terverifikasi**: halaman harga tidak menyebutnya. Bila diminta kartu saat mendaftar, berhenti dan pertimbangkan ulang |

## 2. Buat proyek Supabase

1. Daftar di https://supabase.com (login GitHub atau email), buat organisasi (Free), lalu **New project**.
2. Pilih region terdekat (mis. Singapore), beri password database yang kuat **dan simpan di pengelola password**.
3. Catat dari **Project Settings > API**: `Project URL` dan kunci **anon/publishable**. Kunci `service_role`/secret **jangan pernah** dipakai di aplikasi,
   repo, atau tes, dan jangan ditempel di mana pun.
4. Catat *project ref* (20 huruf kecil di URL dashboard).

## 3. Pasang skema (migrasi)

```bash
npx supabase@3.5.0 login                              # [belum dijalankan] membuka peramban
npx supabase@3.5.0 link --project-ref <ref>           # [belum dijalankan] minta password database
npx supabase@3.5.0 db push --dry-run --remote         # [belum dijalankan] lihat migrasi yang akan dipasang
npx supabase@3.5.0 db push --remote                   # [belum dijalankan]
```

Catatan penting:

* Pada CLI 3.5, perintah `db push` tanpa `--remote` menargetkan database **lokal** [dijalankan: `db push --help`]. Untuk proyek sungguhan wajib `--remote`.
* **Jangan** memakai `--include-seed`. `supabase/seed.sql` membuat akun contoh (10 pasien, 10 klinik, 10 dokter, 1 admin; daftarnya di README;
  akun mitra mendaftarkan authenticator sendiri pada login pertama) dengan password yang tertulis di repo. Berkas itu punya
  penjaga yang menolak dijalankan di luar stack lokal Supabase CLI (memeriksa `ssl = off` dan rahasia JWT demo), tetapi jangan mengandalkan penjaga: `db push` biasa tidak menjalankan seed.
* Migrasi memuat `create extension pg_cron` dan menjadwalkan pembersihan malam (bagian 11). Bila `db push` gagal di langkah itu, aktifkan dulu di
  **Database > Extensions > pg_cron**, lalu jalankan ulang.
* Migrasi yang sudah di-push tidak boleh diedit; perubahan = migrasi baru.
* Migrasi `..._directory_data.sql` memuat direktori klinik OSM (data © kontributor OpenStreetMap, ODbL). Impor ulang: bagian 14.

## 4. Pengaturan Auth di dashboard

Konfigurasi lokal ada di `supabase/config.toml` dan **tidak** otomatis berlaku di proyek hosted; samakan secara manual di
**Authentication**:

| Pengaturan | Nilai | Alasan |
|---|---|---|
| Confirm email (Email provider) | **aktif** | mitra wajib verifikasi email |
| Minimum password length | **12** | aturan mitra; jangan 6 bawaan |
| Email OTP length | **6** | aplikasi meminta kode 6 angka |
| Email OTP expiration | **600 detik** (10 menit, sama dengan lokal; template email menyebut 10 menit) | kode login jangan berlaku lama |
| MFA > TOTP | **aktif** (enroll dan verify) | klinik, dokter, admin wajib |
| Allow new users to sign up | aktif | pasien daftar sendiri lewat kode email |
| Site URL | URL web Anda bila ada (mis. `https://...`), jika tidak biarkan | aplikasi memakai kode, bukan tautan; tautan tidak dipakai |
| Redirect URLs | tambahkan URL web yang dipakai, jika ada | hanya untuk build web |
| Google provider | bagian 6 | |

**Template email** (Authentication > Email Templates): ketiga berkas di `supabase/templates` menampilkan `{{ .Token }}` (kode 6 angka) dan
**wajib** dipasang, kalau tidak pengguna menerima tautan yang tidak dipakai aplikasi:

| Template di dashboard | Isi dari berkas |
|---|---|
| Confirm signup | `supabase/templates/confirmation.html` |
| Magic Link | `supabase/templates/magic_link.html` |
| Reset Password | `supabase/templates/recovery.html` |

Untuk pasien (user baru lewat kode email) Supabase memakai template **Magic Link** untuk akun yang sudah ada dan **Confirm signup** untuk yang baru;
keduanya sudah memuat kode. Template lain (Invite, Change Email, Reauthentication) tidak dipakai.

## 5. SMTP sendiri (wajib)

Menurut https://supabase.com/docs/guides/auth/auth-smtp: pengirim bawaan hanya mengirim ke alamat **anggota tim organisasi** (selain itu galat
"Email address not authorized"), batasnya **2 email/jam**, tanpa SLA. Pasien umum tidak akan menerima kode, jadi SMTP sendiri **wajib**. Setelah SMTP
sendiri diaktifkan lewat dashboard, batas naik menjadi 30 email/jam (angka itu bisa diubah di Authentication > Rate Limits).

Pilihan gratis: **Brevo** (SMTP relay, paket gratis). Menurut halaman Brevo (https://www.brevo.com/free-smtp-server/) gratis sampai **300 email/hari**,
tanpa kartu kredit. Angka ini klaim vendor dan **belum terverifikasi secara independen**; cek halaman harga Brevo sebelum bergantung padanya.
Alternatif yang disebut dokumentasi Supabase: Resend, AWS SES, Postmark, SendGrid, ZeptoMail (kuota gratis masing-masing **belum diverifikasi** di sini).

Langkah (Brevo, **[belum dijalankan]**):

1. Daftar di Brevo, verifikasi **alamat pengirim** (satu email milik Anda cukup untuk uji; domain sendiri lebih baik agar tidak masuk spam).
2. SMTP & API > buat **SMTP key**; host `smtp-relay.brevo.com`, port `587`, username = login SMTP yang ditampilkan.
3. Supabase > Authentication > SMTP Settings > Enable custom SMTP: isi host, port, username, password (SMTP key), dan alamat pengirim `no-reply@...` yang sudah diverifikasi.
4. Uji: daftar sebagai pasien dengan email yang **bukan** anggota tim dan pastikan kode datang.

Dengan batas 300/hari, kira-kira 300 login kode/pendaftaran per hari; bila tidak cukup, tambah penyedia atau ganti pasien ke Google.

## 6. Login Google untuk Android

Mengikuti https://supabase.com/docs/guides/auth/social-login/auth-google (bagian Flutter). **[belum dijalankan]** (butuh akun Google Cloud Anda; gratis).

1. Google Cloud Console > buat proyek > **Google Auth Platform**: isi layar persetujuan (External), nama aplikasi KlinikKu.
2. Buat OAuth client **Web application**. Ini yang dipakai sebagai `serverClientId`. Authorized redirect URI: `https://<ref>.supabase.co/auth/v1/callback`.
3. Buat OAuth client **Android**: package name `id.klinikku.app` dan **SHA-1**. Buat satu client per sidik jari:
   * Debug: `keytool -list -v -keystore ~/.android/debug.keystore -alias androiddebugkey -storepass android -keypass android` **[dijalankan, mencetak SHA1]**
   * Rilis: dari keystore rilis (bagian 12): `keytool -list -v -keystore <berkas.jks> -alias <alias>`.
   Dokumentasi Supabase menyarankan SHA-1 uji dan produksi berbeda, keduanya didaftarkan.
4. Supabase > Authentication > Providers > Google: aktifkan; isi **Client IDs** dengan semua ID (Web **paling depan**, lalu Android), dipisah koma. Dokumentasi
   hanya meminta "Skip nonce check" untuk iOS; jangan aktifkan untuk Android kecuali login gagal karena nonce.
5. Scopes: pastikan `openid` ada (email dan profile bawaan).
6. Isi `config/local.json` (atau berkas konfigurasi build rilis) dengan `"GOOGLE_WEB_CLIENT_ID": "<web client id>"`; aplikasi memakainya sebagai `serverClientId`
   (`lib/data/auth_repository.dart`, `lib/core/env.dart`). Tanpa nilai ini tombol Google tidak berfungsi, tetapi login kode email tetap jalan.

## 7. Admin pertama

1. Jalankan aplikasi pada proyek Anda, buka **Masuk sebagai mitra**, daftar dengan email khusus admin (jangan akun pasien/klinik/dokter) dan password >= 12 karakter,
   verifikasi kode email.
2. Masuk lagi, daftarkan **authenticator** (TOTP) sampai berhasil.
3. Buka `supabase/snippets/make_admin.sql`, ganti `GANTI_DENGAN_EMAIL_ANDA`, jalankan di **SQL Editor** dashboard (peran postgres). Skrip menolak akun tanpa TOTP terverifikasi
   atau yang sudah punya peran lain. Satu baris `admin_promoted` ditulis ke log.
4. Keluar, masuk lagi lewat jalur mitra dengan kode authenticator; Akun > Panel admin muncul.

Mencabut: `update public.profiles set role = 'user' where id = '<id akun>';` (SQL Editor).

### Prosedur admin: memeriksa dokter

Klinik yang memilih email dokter, jadi email itu **tidak bisa dipercaya** sampai dikonfirmasi. Sebelum menekan Setujui pada layar Pemeriksaan dokter:

1. Cocokkan nama dan SIP di data tenaga kesehatan resmi (tautan di layar).
2. Cari nomor telepon dokter atau tempat praktiknya dari sumber resmi (bukan dari klinik yang mendaftarkan), telepon, dan konfirmasi bahwa dokter
   memang praktik di klinik itu dan **email yang tertera di layar** adalah miliknya.
3. Baru centang "Saya sudah menelepon dokter dan mengonfirmasi email dokter", lalu Setujui. Bila tidak terkonfirmasi, tolak dengan alasan.

Centang itu penjaga di layar saja; database tidak memaksakannya. Tanpa langkah ini, klinik bisa mengundang nama dan SIP dokter sungguhan dengan
email miliknya dan membaca data pasien dokter itu (lihat `docs/PRIVACY.md`, butir 5).

## 8. Authenticator hilang (reset)

Aplikasi tidak punya jalur reset (disengaja). Setelah menelepon nomor klinik yang **terverifikasi** (bukan nomor dari formulir):

1. Dashboard > Authentication > Users > pilih pengguna > hapus faktor MFA-nya (nama menu **belum terverifikasi**). Alternatif SQL Editor:
   `delete from auth.mfa_factors where user_id = '<id akun>';` **[belum dijalankan]**.
2. Pengguna masuk dengan password dan diminta mendaftarkan authenticator baru.
3. Catat manual di log: 

```sql
insert into public.audit_logs (actor_id, action, target, target_id, reason)
values (null, 'admin_note', 'user', '<id akun>', 'Reset authenticator setelah verifikasi telepon, <tanggal>');
```

## 9. Backup manual terenkripsi (tidak ada backup otomatis)

Dokumentasi Supabase (https://supabase.com/docs/guides/platform/backups) menyarankan proyek gratis rutin mengekspor data dengan `supabase db dump`. Lakukan minimal mingguan
dan setelah perubahan besar; simpan di komputer/penyimpanan **di luar** Supabase.

```bash
# skema + data; ganti <ref> dan password saat diminta  [belum dijalankan ke proyek hosted]
npx supabase@3.5.0 db dump --remote -f backup_$(date +%F).sql
# alternatif jika hanya data (dijalankan terhadap stack lokal dengan --local: berhasil)
npx supabase@3.5.0 db dump --remote --data-only -f data_$(date +%F).sql
# enkripsi AES-256 dengan GnuPG (gratis); hapus berkas mentah setelahnya  [dijalankan: enkripsi dan dekripsi berhasil, hasil identik]
gpg --symmetric --cipher-algo AES256 -o backup_$(date +%F).sql.gpg backup_$(date +%F).sql
shred -u backup_$(date +%F).sql || rm backup_$(date +%F).sql
```

Berkas backup berisi **rekam medis**: perlakukan sebagai data sensitif, simpan passphrase terpisah (pengelola password), jangan unggah tanpa dienkripsi.

Pulihkan (ke proyek baru atau kosong; **[belum dijalankan]** untuk proyek hosted):

```bash
gpg -d backup_2026-12-11.sql.gpg > backup.sql
psql "postgresql://postgres:<password>@db.<ref>.supabase.co:5432/postgres" -f backup.sql
```

Untuk proyek baru: pasang migrasi lebih dulu (bagian 3) lalu impor `--data-only`, atau impor dump penuh ke database kosong. Uji pemulihan ke database lokal sebelum Anda membutuhkannya.

## 10. Proyek dijeda: cara membangunkan

Bila tidak ada aktivitas 7 hari, proyek dijeda. Dashboard > organisasi > pilih proyek > **Resume project** > konfirmasi. Menurut halaman resmi pausing, proyek
bisa dipulihkan sampai **1 tahun** sejak dijeda (sumber lain masih menyebut 90 hari; cek dashboard dan jangan menunggu). Cara menghindari: ada beberapa permintaan pengguna per hari, atau buka dashboard.
Jadwal pembersihan malam (bagian 11) hanya berjalan saat proyek hidup. Jangan memasang "ping" otomatis untuk mengakali kebijakan jeda tanpa memeriksa ketentuan layanan Supabase.

## 11. pg_cron: pembersihan malam

`supabase/migrations/20261210000500_appointments.sql` menjalankan `cron.schedule('klinikku-nightly-cleanup', '0 18 * * *', 'select private.nightly_cleanup()')`
(18.00 UTC = 01.00 WIB): janji terkonfirmasi yang lewat hari menjadi tidak hadir, check-in yang tak selesai dibatalkan, antrean hari lalu dan kode pasien kedaluwarsa dihapus.
Ketersediaan pg_cron di paket gratis hosted **belum terverifikasi** dari halaman resmi yang dapat dibaca (halaman harga dan Cron tidak menyebut pembatasan paket;
Supabase menyediakan Cron di Dashboard > Integrations > Cron). Periksa setelah `db push`:

```sql
select jobname, schedule, active from cron.job;                       -- harus ada klinikku-nightly-cleanup
select status, start_time from cron.job_run_details order by start_time desc limit 5;
```

Bila tidak tersedia, pembersihan bisa dijalankan manual dari SQL Editor: `select private.nightly_cleanup();` (sebagai postgres). Tanpa pembersihan, janji lama tetap
berstatus terkonfirmasi dan antrean lama menumpuk, tetapi rekam medis dan tagihan tidak terpengaruh.

## 12. Build Android dan tanda tangan rilis

Prasyarat: Flutter 3.47+, **Java 17**, Android SDK **platform 37** (`compileSdk = 37`), dan core library desugaring (sudah dikonfigurasi di `android/app/build.gradle.kts`;
wajib untuk `flutter_local_notifications`). `config/prod.json` (salin dari `config/example.json`, sudah di `.gitignore`) berisi URL dan anon key proyek Anda; jangan menaruh kunci lain.

```bash
flutter build apk --release --dart-define-from-file=config/prod.json   # [belum dijalankan dengan config produksi]
flutter build web --release --dart-define-from-file=config/prod.json
```

Tanpa `android/key.properties`, APK rilis ditandatangani **kunci debug** (cukup untuk uji, tidak untuk dibagikan luas). Membuat kunci rilis:

```bash
keytool -genkeypair -v -keystore ~/klinikku-release.jks -alias klinikku -keyalg RSA -keysize 2048 -validity 10000   # [belum dijalankan]
```

Buat `android/key.properties` (sudah di `.gitignore`, **jangan di-commit**; `*.jks` juga diabaikan):

```
storeFile=C:/path/ke/klinikku-release.jks
storePassword=...
keyAlias=klinikku
keyPassword=...
```

`build.gradle.kts` otomatis memakainya bila berkas ada (**[belum dijalankan]**: build tanpa `key.properties` sudah diuji, jalur dengan keystore belum). **Cadangkan keystore dan passwordnya** di tempat aman: kehilangannya berarti tidak bisa merilis pembaruan
pada aplikasi yang sama. Daftarkan SHA-1 kunci rilis ke OAuth client Android (bagian 6).

## 13. Nonaktifkan proyek Firebase v2

Riwayat git lama memuat konfigurasi Firebase v2 (kunci API Firebase klien bukan rahasia, tetapi proyeknya tidak dipakai lagi). Di Firebase Console proyek lama:
Project settings > batasi/hapus API key, hapus aplikasi Android/iOS/Web, nonaktifkan Authentication dan Firestore (atau hapus proyek di bagian Delete project).
**[belum dijalankan]**. v3 tidak memigrasikan data v2.

## 14. Impor ulang direktori OSM (opsional)

```bash
node tool/import_osm.mjs supabase/migrations/<stempel>_directory_data.sql   # memanggil Overpass sekali, menulis SQL
node --test "tool/*.test.mjs"                                                # tes skrip; perintah ini yang berjalan di Node 22  [dijalankan]
```

Aplikasi tidak pernah memanggil Overpass. Jangan edit migrasi direktori yang sudah di-push: hasil impor baru dibuat sebagai migrasi **baru**
(periksa dahulu isi skrip untuk perilaku penggabungan). Data © kontributor OpenStreetMap (ODbL).

## 15. Uji asap di perangkat nyata (sekali, sebelum rilis)

Lakukan di satu ponsel Android sungguhan dengan APK rilis dan proyek hosted. Pengingat lokal terutama: kelas `LocalReminderScheduler` asli **belum pernah dijalankan di
perangkat** (hanya logikanya diuji dengan fake).

- [ ] Daftar sebagai pasien dengan email non-anggota tim: kode datang lewat SMTP sendiri; profil dan persetujuan tersimpan.
- [ ] "Lanjut dengan Google" berhasil (APK rilis, SHA-1 rilis terdaftar).
- [ ] Buat janji: izin notifikasi diminta; pengingat terjadwal. Buat janji dalam waktu dekat (mis. 2 jam 5 menit lagi) dan pastikan notifikasi "2 jam sebelum" muncul tepat waktu, juga setelah aplikasi ditutup dan ponsel dikunci (uji dengan penghemat baterai).
- [ ] Ubah jadwal dan batalkan: notifikasi lama hilang, yang baru muncul.
- [ ] Mode pesawat: aplikasi menampilkan pesan galat sopan, bukan layar putih.
- [ ] Pemindai QR check-in membaca kode booking; kamera diminta izinnya.
- [ ] Tampilkan QR kode pasien lalu pindai dari akun klinik.
- [ ] Rekam medis dan PDF resep: bagikan/cetak berhasil.
- [ ] Ekspor CSV laporan: lembar bagikan terbuka, berkas terbaca di Excel/Sheets.
- [ ] Putar layar dan skala teks 2.0 (Pengaturan > Aksesibilitas): tak ada teks terpotong; mode gelap terbaca.
- [ ] Aplikasi tidak menampilkan data klinik/pasien lain setelah keluar dan masuk akun lain.

## 16. Daftar sebelum rilis (go-live)

- [ ] Semua tes hijau (README, "Menjalankan tes") dan uji asap bagian 15 selesai.
- [ ] Skrip admin dijalankan; hanya satu admin; authenticator admin dicadangkan (kode pemulihan/aplikasi kedua).
- [ ] `seed.sql` tidak pernah dijalankan ke proyek ini (`select email from auth.users where email like '%@contoh.test'` harus kosong).
- [ ] Template email, password 12, MFA, SMTP sendiri, dan Google diperiksa di dashboard (bagian 4-6).
- [ ] Backup pertama dibuat, dienkripsi, dan **pemulihannya diuji** (bagian 9).
- [ ] `docs/PRIVACY.md` dan halaman Akun > Privasi di aplikasi ditinjau; tentukan kontak resmi permintaan data/penghapusan direktori. Tinjau oleh konsultan hukum
  bila memungkinkan: data kesehatan tergolong data pribadi spesifik menurut UU No. 27 Tahun 2022 (PDP). Aplikasi ini **bukan** hasil kajian hukum.
- [ ] Permenkes No. 24 Tahun 2022 (rekam medis elektronik) mewajibkan penyelenggara sistem elektronik terdaftar dan standar tertentu. **KlinikKu tidak tersertifikasi dan tidak dinilai memenuhinya**;
  jangan memasarkannya sebagai rekam medis elektronik resmi tanpa kajian itu. Verifikasi isi peraturan sendiri; panduan ini tidak mengutipnya.
- [ ] Kunci rilis dibuat, dicadangkan, dan SHA-1-nya terdaftar di Google.
- [ ] Proyek Firebase v2 dinonaktifkan (bagian 13).
- [ ] **Penyalahgunaan kode email (OTP)** (tidak dimitigasi di kode v3): masuk lewat kode memakai `shouldCreateUser: true` tanpa CAPTCHA, dan batas
  email Auth berlaku untuk seluruh proyek (30/jam dengan SMTP sendiri; angka belum terverifikasi dari halaman resmi) ditambah kuota harian SMTP
  (Brevo 300/hari menurut vendor). Satu skrip bisa memblokir login email semua pasien. Mitigasi: naikkan batas email di Authentication > Rate Limits;
  aktifkan CAPTCHA di Authentication (Supabase mendukung hCaptcha dan Cloudflare Turnstile, terverifikasi dari
  https://supabase.com/docs/guides/auth/auth-captcha; gratis atau tidaknya Turnstile dan cakupannya untuk login kode **belum terverifikasi**, dan
  aplikasi v3 belum mengirim token CAPTCHA sehingga mengaktifkannya butuh perubahan kode); sarankan Google sebagai cadangan.
- [ ] **Sesi mitra tidak kedaluwarsa** di paket gratis: HP klinik yang hilang tetap punya akses sampai password diatur ulang (keluar dari semua sesi).
  Catat prosedurnya untuk klinik mitra.
- [ ] Langkah admin "telepon dokter dan konfirmasi email" (bagian 7) dipahami dan dijalankan untuk setiap dokter.
- [ ] pg_graphql tidak dipakai aplikasi; konfigurasi lokal sudah tidak mengekspos skema `graphql_public`. Di proyek hosted, matikan ekstensi
  `pg_graphql` (Database > Extensions) atau pastikan tidak dapat dipakai tamu. **[belum dijalankan]**
- [ ] Batasan yang diterima (README) dikomunikasikan kepada klinik mitra: terutama bahwa pemilik proyek bisa membuka database.
