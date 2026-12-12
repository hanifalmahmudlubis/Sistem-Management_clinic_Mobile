# KlinikKu v3 Implementation Plan

**Goal:** Mengubah KlinikKu dari aplikasi internal satu klinik menjadi aplikasi janji temu klinik Kota Medan untuk masyarakat.

**Architecture:** Aplikasi Flutter berbicara langsung ke Supabase. Semua aturan akses dan transisi status hidup di PostgreSQL (RLS default tolak + fungsi `security definer`); aplikasi hanya menampilkan dan memanggil. Repository di aplikasi berupa kelas abstrak agar tes widget memakai versi palsu di memori.

**Tech Stack:** Flutter 3.47 / Dart 3.13, `supabase_flutter` 2.18, `provider`, `go_router` 18, PostgreSQL + pgTAP lewat Supabase CLI 3.5 (`npx supabase@3.5.0`) dan Docker.

**Spec:** `docs/SPESIFIKASI.md`

## Global Constraints

- Branch `development`. Jangan menyentuh `main`. Push hanya di Task 16.
- Pesan commit kalimat biasa berbahasa Indonesia, **tanpa** awalan `feat:`/`fix:`. `graphify-out/` tidak pernah di-commit.
- RLS aktif pada setiap tabel `public`, default tolak. Tulisan yang mengubah status hanya lewat fungsi database.
- Fungsi `security definer` selalu `set search_path = ''`, dan `execute` dicabut dari `public` lalu diberikan ke peran yang perlu saja.
- Aplikasi dan repo tidak pernah memuat kunci `service_role`. Konfigurasi lewat `--dart-define-from-file=config/local.json` (di-ignore).
- Semua waktu dihitung server dalam `Asia/Jakarta`. SQL memakai `private.clock()`, bukan `now()`, untuk aturan waktu.
- Teks UI bahasa Indonesia; target sentuh ≥ 48 dp; kontras teks ≥ 4.5:1; status tidak hanya dibedakan warna; setiap daftar punya keadaan memuat, kosong, gagal.
- Tidak dibuat: booking keluarga, chat dokter, pembayaran online, BPJS, unggah dokumen izin.
- Data contoh jelas fiktif (nama klinik berawalan "Contoh"). Tidak meniru logo, warna, atau aset Halodoc/Mobile JKN.
- Setiap task selesai dengan `flutter analyze` tanpa masalah, `flutter test --exclude-tags integration` lulus, dan `npx supabase@3.5.0 test db` lulus.

## Review Focus

1. Akun klinik masuk lewat kode email (bukan password) lalu memasukkan authenticator: tetap ditolak (Task 2).
2. HP memakai zona waktu selain WIB, atau booking dekat tengah malam: tanggal dan jam tetap WIB (Task 8, 10).
3. Durasi slot dokter diubah saat sudah ada janji: janji baru tidak boleh tumpang tindih dengan janji lama (Task 8).
4. Tombol Konfirmasi ditekan dua kali atau koneksi putus saat mengirim: satu janji saja, pesan jelas, isian tidak hilang (Task 10).
5. Nama berisi koma, kutip, atau diawali `=`/`+`/`-`/`@` di ekspor CSV: kolom tetap benar dan tidak dijalankan sebagai rumus (Task 14).

## Struktur berkas

```
supabase/config.toml, migrations/*.sql, seed.sql, templates/*.html, tests/*.test.sql
tool/import_osm.mjs                  impor direktori satu kali
config/example.json                  SUPABASE_URL, SUPABASE_ANON_KEY, GOOGLE_WEB_CLIENT_ID
lib/main.dart, app.dart, router.dart
lib/core/       theme, widgets, format, validators, errors, wib (waktu), csv
lib/models/     satu berkas per domain: account, clinic, doctor, appointment, record, invoice, review, admin
lib/data/       satu berkas per repository: kelas abstrak + implementasi Supabase
lib/state/      session.dart, booking_draft.dart
lib/features/   auth, browse, booking, visits, history, account, clinic, doctor, admin
test/fakes/     repository palsu;  test/unit, test/widget
test/integration/   tes terhadap Supabase lokal, tag `integration`
```

## Data dan akses (dipakai semua task)

Skema `private` (tidak terekspos API) memuat pembantu:

| Fungsi | Arti |
|---|---|
| `private.clock() returns timestamptz` | `now()`; tes pgTAP menggantinya di dalam transaksi |
| `private.today() returns date` | tanggal WIB dari `clock()` |
| `private.is_strong() returns boolean` | JWT `aal = 'aal2'` **dan** `amr` memuat metode `password` |
| `private.my_role() returns text` | peran; `clinic`/`doctor`/`admin` hanya bila `is_strong()`, selain itu null |
| `private.my_clinic() returns uuid` | klinik milik akun klinik, status apa pun |
| `private.my_active_clinic() returns uuid` | sama, hanya bila `approved` |
| `private.my_doctor() returns uuid` | baris dokter milik akun dokter |
| `private.clinic_bookable(uuid) returns boolean` | `approved` dan izin belum kedaluwarsa |
| `private.log(action text, target text, target_id uuid, reason text)` | menulis `audit_logs` |

Galat bisnis memakai `raise exception using errcode = 'P0001', message = '<kode>'`. Kode (`slot_taken`, `limit_active`, dan seterusnya) diterjemahkan ke bahasa Indonesia oleh `lib/core/errors.dart`.

---

## Tahap 1: fondasi, login, jelajah tamu

### Task 1: Ganti fondasi Firebase dengan Supabase

**Files:**
- Delete: `firebase.json`, `firestore.rules`, `firestore.indexes.json`, `android/app/google-services.json`, `lib/firebase_options.dart`, `test/rules/`, `test/app_flow_test.dart`, `linux/`, `macos/`, `windows/`, dan seluruh `lib/features`, `lib/data`, `lib/state`, `lib/models` v2
- Create: `supabase/config.toml`, `supabase/templates/{confirmation,magic_link,recovery}.html`, `config/example.json`, `lib/core/{env,errors}.dart`, `lib/router.dart`, `dart_test.yaml`
- Modify: `pubspec.yaml`, `.gitignore`, `lib/main.dart`, `lib/app.dart`, `lib/core/logic.dart`, `android/**`, `web/index.html`, `web/manifest.json`, `ios/Runner/Info.plist`
- Test: `test/unit/errors_test.dart`, `test/widget/app_boot_test.dart`

**Interfaces:**
- Produces: `class Env { static const supabaseUrl, supabaseAnonKey, googleWebClientId; static bool get isConfigured; }`; `class AppException implements Exception { final String code; final String message; }`; `AppException toAppException(Object error)`; `GoRouter buildRouter(...)`; `class KlinikApp extends StatelessWidget`.

- [ ] **Step 1:** Nyalakan Docker Desktop, jalankan `npx supabase@3.5.0 init`, lalu atur `config.toml`: `minimum_password_length = 12`, `enable_confirmations = true`, `otp_length = 6`, TOTP enroll dan verify aktif, ketiga template email menampilkan `{{ .Token }}`.
- [ ] **Step 2:** Tulis tes gagal: `toAppException` memetakan `PostgrestException(message: 'slot_taken', code: 'P0001')` ke "Jam ini baru saja diambil. Pilih jam lain.", `SocketException` ke "Tidak ada koneksi internet.", dan galat tak dikenal ke "Terjadi kesalahan. Coba lagi." tanpa teks asli. Tes boot: tanpa konfigurasi, aplikasi menampilkan "Konfigurasi belum diisi", bukan crash.
- [ ] **Step 3:** Jalankan `flutter test`; harus gagal karena simbol belum ada.
- [ ] **Step 4:** Hapus berkas v2. Pasang `supabase_flutter`, `go_router`, `google_sign_in`, `shared_preferences`, `url_launcher`; cabut semua paket Firebase. Di `logic.dart` sisakan `InvoiceItem`, `invoiceTotal`, `validateInvoiceItems`, `summarizeSchedule`, `ageOn`, dan sesuaikan `test/logic_test.dart` menjadi `test/unit/logic_test.dart`.
- [ ] **Step 5:** Android: hapus plugin `google-services`, `applicationId` dan `namespace` menjadi `id.klinikku.app` (pindahkan `MainActivity.kt`), `minSdk = flutter.minSdkVersion`, izin cleartext hanya di manifest debug. Versi aplikasi `3.0.0+3`.
- [ ] **Step 6:** Jalankan `flutter analyze`, `flutter test`, `npx supabase@3.5.0 start`, `flutter build apk --debug`. Semua berhasil; `git grep -i firebase -- lib android pubspec.yaml` kosong.
- [ ] **Step 7:** Commit "Ganti fondasi Firebase dengan Supabase dan hapus kode v2".

### Task 2: Skema akun dan katalog beserta aturan akses

**Files:**
- Create: `supabase/migrations/20261210000100_identity.sql`, `20261210000200_catalog.sql`, `supabase/seed.sql`
- Test: `supabase/tests/00_helpers.sql`, `01_identity.test.sql`, `02_catalog.test.sql`

**Interfaces:**
- Produces tabel: `profiles(id, role, full_name, phone, consent_at)`, `audit_logs(id, actor_id, action, target, target_id, reason, created_at)`, `specialties(id, name)`, `clinics(id, owner_id, name, kind, address, district, lat, lng, phone, description, opening_hours jsonb, status, status_reason, license_expires_on, rating_avg, rating_count)`, `clinic_licenses(clinic_id, license_no, nib, pj_name, pj_sip, pj_sip_expires_on, contact_name, contact_phone, declared_at)`, `doctors(id, clinic_id, user_id, name, specialty_id, fee, slot_minutes, bio, status, status_reason)`, `doctor_licenses(doctor_id, email, sip, sip_expires_on)`, `doctor_sessions(id, doctor_id, weekday, start_time, end_time)`, `directory_clinics(id, osm_id, name, lat, lng, district, claimed_by)`.
- Nilai: `profiles.role` ∈ `user|clinic|doctor|admin`; `clinics.status` ∈ `draft|submitted|needs_revision|approved|rejected|suspended`; `doctors.status` ∈ `pending|approved|rejected|inactive`; `kind` ∈ `pratama|utama`; `district` hanya 21 kecamatan Kota Medan.
- Produces fungsi: semua pembantu `private.*` di atas; `complete_profile(p_full_name text, p_phone text, p_consent boolean)`; `search_clinics(p_query text, p_district text, p_specialty int, p_open_today boolean, p_sort text, p_limit int, p_offset int)`.
- Produces pembantu tes: `tests.login(uid uuid, aal text, amr text[])`, `tests.anon()`, `tests.set_clock(timestamptz)`, dan akun tetap `tests.uid('patient_a'|'patient_b'|'clinic_a'|'clinic_b'|'doctor_a'|'doctor_a2'|'doctor_b'|'admin')`. `doctor_a` dan `doctor_a2` satu klinik.

- [ ] **Step 1:** Tulis tes pgTAP yang gagal:
  - Akun baru selalu `role = 'user'` walau metadata pendaftaran berisi `role: admin`; `update profiles set role = 'admin'` ditolak.
  - `complete_profile(..., false)` gagal dengan `consent_required`.
  - Tamu membaca klinik `approved` dan dokter `approved` di dalamnya; tidak membaca status lain, izin yang kedaluwarsa, `clinic_licenses`, `doctor_licenses`, atau `profiles`.
  - `my_role()` akun klinik: null pada `aal1`; null pada `aal2` dengan `amr {otp,totp}`; `clinic` pada `aal2` dengan `amr {password,totp}`.
  - Klinik A tidak membaca atau mengubah data klinik B. `audit_logs` hanya terbaca admin, dan tidak bisa diubah siapa pun.
  - `search_clinics` menemukan klinik lewat nama klinik, nama dokter, dan spesialis; filter kecamatan dan buka hari ini bekerja.
  - Tes umum: setiap tabel `public` punya RLS aktif, dan tidak ada fungsi `security definer` di `public` tanpa `search_path` tetap.
- [ ] **Step 2:** Jalankan `npx supabase@3.5.0 test db`; harus gagal.
- [ ] **Step 3:** Tulis migrasi. Klinik dan dokter tidak diberi hak `update` langsung pada kolom `status`, `rating_*`, `owner_id`, `license_expires_on`, `name`, `address`, atau `district`. `seed.sql` berisi 3 klinik contoh, 5 dokter, 12 spesialisasi, serta akun contoh setiap peran.
- [ ] **Step 4:** Jalankan `npx supabase@3.5.0 db reset`, lalu `test db`; semua lulus.
- [ ] **Step 5:** Commit "Tambah skema akun dan katalog klinik dengan aturan akses per baris".

### Task 3: Login user, klinik, dokter, dan admin

**Files:**
- Create: `lib/models/account.dart`, `lib/data/auth_repository.dart`, `lib/state/session.dart`, `lib/features/auth/{sign_in_screen,email_code_screen,complete_profile_screen,partner_sign_in_screen,partner_sign_up_screen,mfa_enroll_screen,mfa_challenge_screen,reset_password_screen}.dart`
- Modify: `lib/router.dart`, `lib/main.dart`
- Test: `test/fakes/fake_auth_repository.dart`, `test/unit/session_test.dart`, `test/widget/auth_test.dart`, `test/integration/auth_test.dart`

**Interfaces:**
- Consumes: `complete_profile`, tabel `profiles`.
- Produces: `enum Role { user, clinic, doctor, admin }`; `enum SessionStage { loading, guest, needsProfile, needsMfaEnroll, needsMfaCode, needsPasswordSignIn, ready }`; `class Session extends ChangeNotifier { SessionStage get stage; Account? get account; Role? get role; }`.
- Produces: `abstract class AuthRepository` dengan `signInWithGoogle()`, `sendEmailCode(String email)`, `verifyEmailCode(String email, String code)`, `signUpPartner(String email, String password)`, `verifyPartnerEmail(String email, String code)`, `signInPartner(String email, String password)`, `enrollTotp() → TotpSetup(factorId, secret, uri)`, `verifyTotp(String factorId, String code)`, `sendPasswordReset(String email)`, `completeProfile(...)`, `signOut()`.
- Produces: rute `/masuk?next=<path>`, `/mitra/masuk`, `/mitra/daftar`.

- [ ] **Step 1:** Tulis tes gagal: tamu membuka `/` tanpa diarahkan; rute yang perlu login mengarah ke `/masuk?next=` dan kembali ke `next` sesudahnya; `next` yang bukan path internal (`https://jahat.id`, `//jahat.id`) diganti `/`; layar user tidak punya kolom password; password mitra 11 karakter ditolak dan 12 diterima; mitra tanpa TOTP masuk `needsMfaEnroll`; mitra yang masuk lewat kode email masuk `needsPasswordSignIn`.
- [ ] **Step 2:** Jalankan; harus gagal.
- [ ] **Step 3:** Implementasi. Android memakai `google_sign_in` + `signInWithIdToken`; web memakai `signInWithOAuth`. Tombol Google disembunyikan bila `googleWebClientId` kosong. Setelah verifikasi email, mitra diminta masuk lagi dengan password.
- [ ] **Step 4:** Tes integrasi terhadap Supabase lokal, dengan kode email dibaca dari API Mailpit: login user lewat kode berhasil; alur mitra daftar → verifikasi → password → TOTP menghasilkan sesi `aal2`.
- [ ] **Step 5:** Jalankan `flutter test` dan `flutter test --tags integration`; lulus. Commit "Tambah login mudah untuk user dan login dua langkah untuk mitra".

### Task 4: Tema baru dan jelajah tanpa login

**Files:**
- Create: `lib/core/{theme,widgets,wib}.dart`, `lib/models/{clinic,doctor}.dart`, `lib/data/catalog_repository.dart`, `lib/features/browse/{home_screen,search_screen,clinic_screen,directory_clinic_screen}.dart`, `lib/features/shell/app_shell.dart`
- Modify: `lib/router.dart`, `docs/DESIGN_SYSTEM.md`
- Test: `test/fakes/fake_catalog_repository.dart`, `test/unit/wib_test.dart`, `test/widget/browse_test.dart`

**Interfaces:**
- Consumes: `search_clinics`, `Session`.
- Produces: `abstract class CatalogRepository { Future<List<ClinicSummary>> search(ClinicFilter f, {int offset}); Future<ClinicDetail> clinic(String id); Future<List<Specialty>> specialties(); Future<List<DirectoryClinic>> directory({String query}); }`.
- Produces: `wib.dart`: `DateTime toWib(DateTime utc)`, `String formatWibTime(DateTime)`, `String formatWibDate(DateTime)`.
- Produces: `AsyncView<T>` (memuat, kosong, gagal dengan "Coba lagi"), `StatusLabel`, `PrimaryButton(onPressed: Future<void> Function()?)` yang mengunci diri selama proses.
- Produces: `AppShell` dengan tab Beranda, Janji, Riwayat, Akun untuk tamu dan user. Task 6, 7, 11, dan 12 menambahkan tab mitra.

- [ ] **Step 1:** Gunakan skill `frontend-design` untuk arah visual, lalu tulis token warna, huruf, dan jarak ke `DESIGN_SYSTEM.md`.
- [ ] **Step 2:** Tulis tes gagal: tamu melihat daftar klinik; tab Janji tamu berisi ajakan masuk; klinik direktori berlabel "Belum bergabung" tanpa tombol "Buat janji" dan punya "Ini klinik saya? Daftarkan"; teks "© kontributor OpenStreetMap" tampil bersama direktori; gagal memuat menampilkan "Coba lagi"; `formatWibTime(DateTime.utc(2026, 12, 10, 17, 30))` = `00.30`, dan tanggalnya 11 Desember.
- [ ] **Step 3:** Implementasi sampai tes lulus. Pencarian ditunda 350 ms dan hasil usang diabaikan.
- [ ] **Step 4:** Uji tampilan pada lebar 360 dan 1280 serta skala teks 2.0; tidak ada overflow. Commit "Tambah beranda, pencarian, dan detail klinik tanpa login".

### Task 5: Impor direktori OpenStreetMap

**Files:**
- Create: `tool/import_osm.mjs`, `tool/import_osm.test.mjs`, `supabase/migrations/20261210000300_directory_data.sql` (hasil skrip)

**Interfaces:**
- Produces: `export function toDirectoryRows(overpassJson, boundary, districts) → {osm_id, name, lat, lng, district}[]`.

- [ ] **Step 1:** Tulis tes gagal (`node --test tool/`): entri tanpa nama, `puskesmas`/`puskemas` (huruf besar-kecil bebas), titik di luar poligon Kota Medan, dan `osm_id` ganda dibuang; kutip tunggal pada nama lolos ke SQL dengan benar.
- [ ] **Step 2:** Implementasi. Batas kota dan kecamatan diambil dari relasi administratif OSM. Aplikasi tidak pernah memanggil Overpass. User-Agent generik tanpa data pribadi.
- [ ] **Step 3:** Jalankan skrip sekali, periksa 20 baris acak, `db reset`, dan catat jumlah barisnya di header migrasi bersama tanggal dan lisensi ODbL. Commit "Impor direktori awal klinik Medan dari OpenStreetMap".

---

## Tahap 2: pendaftaran klinik, dokter, dan admin

### Task 6: Verifikasi klinik dan dokter di database, lalu layar klinik

**Files:**
- Create: `supabase/migrations/20261210000400_verification.sql`, `lib/data/clinic_repository.dart`, `lib/features/clinic/{onboarding_screen,status_screen,profile_screen,doctors_screen,doctor_form_screen,sessions_editor}.dart`, `lib/features/auth/doctor_invite_screen.dart`
- Test: `supabase/tests/03_verification.test.sql`, `test/fakes/fake_clinic_repository.dart`, `test/widget/clinic_onboarding_test.dart`

**Interfaces:**
- Produces tabel: `clinic_changes(id, clinic_id, payload jsonb, status, reason)`, `clinic_checks(clinic_id, license_ok, nib_ok, sip_ok, phone_ok, phone_source, admin_id)`, `doctor_invites(id, doctor_id, email, code_hash, expires_at, used_at)`.
- Produces fungsi klinik: `start_clinic(p_directory_id uuid) returns uuid`, `save_clinic_draft(p jsonb)`, `submit_clinic()`, `request_clinic_change(p jsonb)`, `add_doctor(p jsonb) returns uuid`, `update_doctor(p_doctor uuid, p jsonb)`, `set_doctor_active(p_doctor uuid, p_active boolean)`, `create_doctor_invite(p_doctor uuid) returns text`.
- Produces fungsi dokter: `accept_doctor_invite(p_code text)`.
- Produces fungsi admin: `decide_clinic(p_clinic uuid, p_decision text, p_reason text, p_checks jsonb)`, `decide_clinic_change(p_change uuid, p_approve boolean, p_reason text)`, `decide_doctor(p_doctor uuid, p_approve boolean, p_reason text)`, `suspend_clinic(p_clinic uuid, p_reason text)`, `reactivate_clinic(p_clinic uuid, p_reason text)`, `add_admin_note(p_target text, p_target_id uuid, p_note text)`.

- [ ] **Step 1:** Tulis tes pgTAP gagal:
  - Alur `draft → submitted → needs_revision → submitted → approved ⇄ suspended`; `rejected` akhir. Transisi lain gagal `invalid_transition`.
  - `start_clinic` gagal tanpa `is_strong()`, dan gagal `account_in_use` bagi user yang pernah membuat profil pasien.
  - NIB selain 13 angka, izin atau SIP kedaluwarsa, dan pernyataan kosong gagal saat `submit_clinic`.
  - Nomor izin atau NIB yang dipakai klinik `submitted|approved|suspended` lain gagal `license_in_use`/`nib_in_use`, tanpa peduli spasi dan huruf besar-kecil.
  - `decide_clinic('approved')` gagal `checks_incomplete` bila satu dari empat pemeriksaan false atau `phone_source` kosong. Tolak, perbaikan, dan bekukan tanpa alasan gagal `reason_required`.
  - Usulan perubahan tidak mengubah `clinics` sebelum disetujui.
  - Undangan: kode salah, lewat 7 hari, sudah dipakai, atau email berbeda semuanya gagal `invite_invalid`. Dokter baru tampil untuk tamu hanya setelah `decide_doctor(true)`.
  - Mengubah nama atau SIP dokter yang sudah `approved` lewat `update_doctor` mengembalikannya ke `pending`; mengubah tarif, bio, atau durasi tidak.
  - Setiap fungsi admin menulis tepat satu baris `audit_logs`; akun bukan admin gagal `forbidden`.
- [ ] **Step 2:** Tulis migrasi sampai lulus. Persetujuan klinik mengisi `directory_clinics.claimed_by`, sehingga entri direktori hilang. Kode undangan disimpan sebagai hash.
- [ ] **Step 3:** Tulis tes widget gagal: formulir tiga langkah menyimpan draf tiap langkah; alasan penolakan tampil di layar status; nama dan alamat klinik yang sudah disetujui hanya bisa diajukan sebagai usulan; peringatan izin muncul pada sisa 30 hari dan tidak pada 31 hari.
- [ ] **Step 4:** Implementasi layar dengan `ClinicRepository` yang membungkus fungsi di atas. Commit "Tambah pendaftaran klinik berizin dan undangan dokter".

### Task 7: Panel admin

**Files:**
- Create: `lib/models/admin.dart`, `lib/data/admin_repository.dart`, `lib/features/admin/{overview_screen,review_queue_screen,clinic_review_screen,doctor_review_screen,clinics_screen,audit_log_screen}.dart`, `supabase/snippets/make_admin.sql`
- Test: `test/fakes/fake_admin_repository.dart`, `test/widget/admin_test.dart`

**Interfaces:**
- Consumes: fungsi admin Task 6.
- Produces: `abstract class AdminRepository` dengan `overview()`, `pending()`, `clinicFile(String id)`, satu metode per fungsi admin, dan `auditLog({int offset})`.

- [ ] **Step 1:** Tulis tes gagal: "Setujui" mati sampai empat centang dan sumber nomor telepon terisi; layar meminta nomor dari sumber selain formulir; bekukan meminta alasan dan konfirmasi yang menyebut janji mendatang akan batal; peran selain admin yang membuka `/admin` diarahkan ke `/`.
- [ ] **Step 2:** Implementasi. Layar pemeriksaan menyediakan tautan ke OSS dan pemeriksaan tenaga kesehatan resmi; buka dan pastikan kedua URL hidup sebelum menuliskannya.
- [ ] **Step 3:** Tes lulus. Commit "Tambah panel admin untuk memeriksa dan membekukan klinik".

---

## Tahap 3: janji, antrean, rekam medis, tagihan

### Task 8: Booking dan antrean di database

**Files:**
- Create: `supabase/migrations/20261210000500_appointments.sql`
- Test: `supabase/tests/04_booking.test.sql`, `05_queue.test.sql`, `test/integration/booking_race_test.dart`

**Interfaces:**
- Produces tabel: `appointments(id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at, is_walk_in, status, cancel_reason, booking_code, queue_no, queue_date, reschedule_count, completed_at)`, `appointment_notes(appointment_id, complaint)`, `health_profiles(user_id, birth_date, gender, allergies)`, `doctor_time_off(id, doctor_id, from_date, to_date, note)`, `queue_states(doctor_id, queue_date, current_no, waiting_nos int[])`, `patient_codes(id, user_id, code_hash, expires_at, used_at)`, `notifications(id, user_id, title, body, appointment_id, read_at, created_at)`.
- `appointments.status` ∈ `confirmed|checked_in|in_progress|completed|cancelled|no_show`.
- Produces fungsi: `available_slots(p_doctor uuid, p_date date) returns table(starts_at timestamptz, ends_at timestamptz)` (tamu boleh); `book(p_doctor uuid, p_starts_at timestamptz, p_complaint text) returns uuid`; `cancel_my_appointment(p_id uuid)`; `reschedule(p_id uuid, p_starts_at timestamptz)`; `create_patient_code() returns text`.
- Produces fungsi klinik: `check_in(p_code text) returns uuid`; `add_walk_in(p_doctor uuid, p_name text, p_phone text, p_patient_code text) returns uuid`; `clinic_cancel(p_id uuid, p_reason text)`; `mark_no_show(p_id uuid)`; `time_off_conflicts(p_doctor uuid, p_from date, p_to date)`; `add_time_off(p_doctor uuid, p_from date, p_to date, p_note text, p_cancel_conflicts boolean)`.
- Produces fungsi dokter: `call_next() returns uuid`; `skip_patient(p_id uuid)`.

- [ ] **Step 1:** Tulis tes pgTAP gagal untuk booking:
  - Slot mengikuti sesi, durasi, cuti, jam lewat, dan batas 30 hari. Klinik tidak `clinic_bookable` dokter tidak `approved`, atau SIP-nya kedaluwarsa pada tanggal janji menghasilkan nol slot, dan `book` gagal `not_bookable`.
  - Pada jam server `2026-12-10 17:30Z`, hari ini adalah 11 Desember.
  - Waktu di luar slot sah gagal `slot_invalid`; slot terisi gagal `slot_taken`.
  - Durasi diubah dari 30 ke 45 menit saat 09.00–09.30 terisi: slot 09.00–09.45 tidak ditawarkan dan `book` gagal.
  - Janji mendatang keempat gagal `limit_active`; janji kedua pada klinik dan hari sama gagal `limit_daily`.
  - Batal dan ubah jadwal gagal `too_late` pada 119 menit sebelum mulai dan berhasil pada 121; perubahan ketiga gagal `reschedule_limit`; ubah ke dokter lain tidak mungkin; bila slot baru terisi, slot lama tetap terpegang.
  - Izin klinik yang kedaluwarsa tidak membatalkan janji yang ada.
  - Pembekuan membatalkan `confirmed|checked_in|in_progress` dengan alasan "Klinik sedang tidak melayani", membuat notifikasi, dan klinik itu langsung membaca nol baris `appointments`.
- [ ] **Step 2:** Tulis tes pgTAP gagal untuk antrean:
  - `check_in` hanya untuk klinik sendiri dan hari janji; nomor mulai 1 per dokter per hari.
  - `call_next` mengambil nomor terkecil yang menunggu dan gagal `still_in_progress` bila masih ada pasien diperiksa. Pasien yang dilewati pindah ke akhir giliran tanpa ganti nomor.
  - `queue_states` tidak memuat kolom nama, telepon, atau id pasien.
  - `add_walk_in` tanpa kode menghasilkan `patient_id` null walau nama dan telepon sama dengan akun yang ada. Kode pasien lewat 10 menit atau sudah dipakai gagal `patient_code_invalid`.
  - `mark_no_show` gagal pada menit ke-29 dan berhasil pada menit ke-30.
  - Cuti dengan janji bentrok gagal `has_conflicts` kecuali `p_cancel_conflicts = true`, yang membatalkan dengan alasan "Dokter cuti".
- [ ] **Step 3:** Tulis migrasi. Anti bentrok memakai `exclude using gist (doctor_id with =, tstzrange(starts_at, ends_at) with &&) where (not is_walk_in and status not in ('cancelled','no_show'))`. `book` mengambil advisory lock per user agar batas janji tahan permintaan serentak. Kode booking 6 karakter dari `ABCDEFGHJKMNPQRSTUVWXYZ23456789`. Trigger perubahan status klinik menangani pembekuan. `appointments`, `queue_states`, dan `notifications` masuk publikasi realtime.
- [ ] **Step 4:** Tambah pekerjaan `pg_cron` pukul 01.00 WIB untuk janji hari sebelumnya: `confirmed` menjadi `no_show`, `checked_in` menjadi `cancelled` dengan alasan "Kunjungan tidak diselesaikan", `in_progress` dibiarkan agar dokter bisa mengirim rekam medis.
- [ ] **Step 5:** Tes integrasi: 10 user memesan slot yang sama serentak; tepat 1 berhasil dan 9 mendapat `slot_taken`. Satu user memesan 5 slot serentak di klinik berbeda; tepat 3 berhasil.
- [ ] **Step 6:** Semua lulus. Commit "Tambah booking anti bentrok dan antrean per dokter di database".

### Task 9: Rekam medis dan tagihan di database

**Files:**
- Create: `supabase/migrations/20261210000600_records_billing.sql`
- Test: `supabase/tests/06_privacy_matrix.test.sql`, `07_billing.test.sql`

**Interfaces:**
- Produces tabel: `medical_records(id, appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, subjective, objective, assessment, plan, prescriptions jsonb, patient_note, created_at)`, `record_addenda(id, record_id, author_id, body, created_at)`, `services(id, clinic_id, name, price, active)`, `invoices(id, clinic_id, appointment_id, patient_id, patient_name, number, status, method, total, void_reason, paid_at, created_at)`, `invoice_items(id, invoice_id, name, price, qty)`.
- Resep: array `{name, dose, instructions}`. `invoices.status` ∈ `unpaid|paid|void`; `method` ∈ `cash|transfer|qris|debit`.
- Produces fungsi: `submit_record(p_appointment uuid, p jsonb) returns uuid`, `add_addendum(p_record uuid, p_body text)`, `create_invoice(p_appointment uuid, p_items jsonb) returns uuid`, `pay_invoice(p_id uuid, p_method text)`, `void_invoice(p_id uuid, p_reason text)`.

- [ ] **Step 1:** Tulis `06_privacy_matrix.test.sql` yang gagal, satu asersi untuk **setiap sel** matriks §5 spec. Yang wajib nol baris pada `medical_records` dan `record_addenda`: tamu, pasien B, klinik A, klinik B, dokter lain di klinik sama, dokter B, admin, dan dokter penulis pada sesi `aal1`. Yang wajib satu baris: pasien A dan dokter penulis.
- [ ] **Step 2:** Tambah asersi: klinik dan admin membaca nol baris `appointment_notes` dan `health_profiles`; dokter membacanya sejak janji dibuat, masih bisa 23 jam setelah selesai, tidak bisa setelah 25 jam, dan tidak bisa setelah batal; `update` dan `delete` rekam medis ditolak untuk semua peran; dokter nonaktif atau dari klinik beku membaca miliknya tapi `submit_record` gagal `forbidden`; diagnosis kosong gagal `assessment_required`; rekam medis kunjungan langsung tanpa akun hanya terbaca penulis.
- [ ] **Step 3:** Tulis tes tagihan gagal: total dihitung server walau klien mengirim `total`; harga negatif atau `qty < 1` ditolak; tagihan `paid` tidak bisa diubah, hanya `void` dengan alasan; dokter membaca nol baris; nomor `INV-YYYYMMDD-NNN` unik per klinik per hari saat dibuat serentak.
- [ ] **Step 4:** Tulis migrasi sampai lulus. `submit_record` menyimpan rekam medis, menyelesaikan janji, dan memperbarui `queue_states` dalam satu transaksi. Commit "Tambah rekam medis tertutup dan catatan tagihan".

### Task 10: Janji, antrean, dan riwayat untuk user

**Files:**
- Create: `lib/models/{appointment,record,invoice}.dart`, `lib/data/patient_repository.dart`, `lib/state/booking_draft.dart`, `lib/features/booking/{booking_screen,booking_done_screen}.dart`, `lib/features/visits/{visits_screen,visit_screen,reschedule_screen}.dart`, `lib/features/history/{history_screen,record_screen,invoice_screen}.dart`, `lib/features/account/{account_screen,health_profile_screen,patient_code_screen}.dart`, `lib/core/prescription_pdf.dart`
- Test: `test/fakes/fake_patient_repository.dart`, `test/unit/{booking_draft,prescription_pdf}_test.dart`, `test/widget/{booking,visits,history}_test.dart`

**Interfaces:**
- Consumes: fungsi Task 8 dan 9, `Session`, `PrimaryButton`, `wib.dart`.
- Produces: `class BookingDraft extends ChangeNotifier { String? doctorId; DateTime? date; DateTime? startsAt; String complaint; Future<void> restore(); void clear(); }`. Hanya dokter, tanggal, dan jam disimpan ke `shared_preferences`; keluhan hanya di memori.
- Produces: `Stream<QueueView> watchQueue(Appointment a)` dengan `QueueView(int? myNo, int? currentNo, int ahead)`; `Future<Uint8List> buildPrescriptionPdf(MedicalRecord r)`.

- [ ] **Step 1:** Tulis tes gagal:
  - Tamu memilih dokter, tanggal, dan jam, menekan "Buat janji", masuk, melengkapi profil, lalu kembali dengan pilihan utuh dan bisa mengonfirmasi. Pilihan juga utuh setelah aplikasi dimuat ulang (alur OAuth web).
  - Dua ketukan cepat pada Konfirmasi memanggil `book` satu kali. Koneksi putus menampilkan pesan, isian tetap ada, dan sebelum mencoba ulang aplikasi memeriksa apakah janji pada jam itu sudah tersimpan.
  - `slot_taken` memuat ulang slot dan mempertahankan keluhan.
  - Jam tampil WIB walau zona perangkat UTC+9.
  - Antrean nomor 12, sedang 9, menunggu `[10, 11, 12]` menampilkan "2 orang lagi sebelum Anda".
  - "Ubah jadwal" dan "Batalkan" mati dengan penjelasan saat kurang dari 2 jam.
  - PDF resep memuat nama pasien, dokter, klinik, tanggal, dan setiap baris resep, tanpa diagnosis.
- [ ] **Step 2:** Pasang `qr_flutter`, `pdf`, `printing`, lalu implementasi sampai lulus. Realtime yang putus ditandai "Menyambung kembali" dan data dimuat ulang saat tersambung.
- [ ] **Step 3:** Commit "Tambah booking, antrean langsung, dan riwayat berobat untuk user".

### Task 11: Operasional klinik

**Files:**
- Create: `lib/features/clinic/{today_screen,check_in_screen,walk_in_screen,calendar_screen,time_off_screen,services_screen,invoices_screen,invoice_form_screen}.dart`
- Modify: `lib/data/clinic_repository.dart`, `lib/features/shell/app_shell.dart`, manifest Android dan `Info.plist` (izin kamera)
- Test: `test/widget/clinic_ops_test.dart`

**Interfaces:**
- Consumes: fungsi klinik Task 8 dan 9.
- Produces: tab klinik Hari ini, Kalender, Dokter, Tagihan, Lainnya.

- [ ] **Step 1:** Tulis tes gagal: kode booking huruf kecil dan berspasi diterima; izin kamera ditolak tetap menyediakan ketik kode; cuti menampilkan daftar janji bentrok sebelum konfirmasi; janji yang dibatalkan klinik menampilkan tombol telepon dan WhatsApp; tidak ada teks keluhan atau diagnosis di layar mana pun; klinik belum disetujui hanya melihat status, profil, dan dokter.
- [ ] **Step 2:** Pasang `mobile_scanner`, implementasi sampai lulus. Commit "Tambah check-in, kalender, cuti, dan tagihan klinik".

### Task 12: Ruang kerja dokter

**Files:**
- Create: `lib/data/doctor_repository.dart`, `lib/features/doctor/{queue_screen,patient_screen,record_form_screen,archive_screen,schedule_screen}.dart`
- Test: `test/fakes/fake_doctor_repository.dart`, `test/widget/doctor_test.dart`

**Interfaces:**
- Consumes: `call_next`, `skip_patient`, `submit_record`, `add_addendum`, `buildPrescriptionPdf`.
- Produces: tab dokter Antrean, Arsip, Jadwal, Akun.

- [ ] **Step 1:** Tulis tes gagal: kirim tanpa diagnosis menampilkan galat di kolomnya; kirim meminta konfirmasi bahwa isi tidak bisa diubah; kembali dengan isian belum terkirim meminta konfirmasi; gagal kirim mempertahankan isian; arsip hanya menawarkan "Tambah catatan", bukan ubah; isian rekam medis tidak ditulis ke penyimpanan perangkat.
- [ ] **Step 2:** Implementasi sampai lulus. Commit "Tambah antrean dan rekam medis untuk dokter".

---

## Tahap 4: pelengkap dan penyelesaian

### Task 13: Favorit, ulasan, laporan pengguna, pemberitahuan, pengingat

**Files:**
- Create: `supabase/migrations/20261210000700_engagement.sql`, `lib/models/review.dart`, `lib/core/reminders.dart`, `lib/features/account/{favorites_screen,notifications_screen}.dart`, `lib/features/browse/{reviews_section,report_sheet}.dart`, `lib/features/admin/reports_screen.dart`
- Modify: `patient_repository.dart`, `clinic_repository.dart`, `admin_repository.dart`, `clinic_screen.dart`, `visit_screen.dart`, `android/app/build.gradle.kts` (desugaring)
- Test: `supabase/tests/08_engagement.test.sql`, `test/unit/reminders_test.dart`, `test/widget/engagement_test.dart`

**Interfaces:**
- Produces tabel: `favorites(user_id, clinic_id)`, `reviews(id, appointment_id, clinic_id, user_id, rating, body, reply, hidden_at)`, `abuse_reports(id, reporter_id, clinic_id, review_id, reason, status)`.
- Produces fungsi: `add_review(p_appointment uuid, p_rating int, p_body text)`, `reply_review(p_review uuid, p_reply text)`, `report(p_clinic uuid, p_review uuid, p_reason text)`, `resolve_report(p_id uuid, p_action text, p_note text)`, `hide_review(p_review uuid, p_reason text)`.
- Produces: `List<Reminder> remindersFor(Appointment a, DateTime now)`; `abstract class ReminderScheduler { Future<void> sync(List<Appointment> upcoming); }`.

- [ ] **Step 1:** Tulis tes pgTAP gagal: ulasan hanya untuk janji `completed` milik sendiri, satu per janji, rating 1–5, gagal `review_closed` pada hari ke-31; tamu membaca ulasan tanpa `user_id` dan `appointment_id`, dengan nama disamarkan ("S*** A***"); ulasan tersembunyi tidak dihitung dalam rata-rata; laporan terbaca pelapor dan admin saja.
- [ ] **Step 2:** Tulis tes pengingat gagal: janji Jumat 10.00 WIB menghasilkan Kamis 18.00 dan Jumat 08.00 WIB; waktu yang sudah lewat tidak dijadwalkan; ubah jadwal atau batal menghapus pengingat lama; teksnya memuat "Cek status di aplikasi sebelum berangkat" dan tidak memuat keluhan atau spesialis.
- [ ] **Step 3:** Pasang `flutter_local_notifications` dan `timezone`, implementasi sampai lulus. Izin notifikasi diminta setelah booking pertama. Di web pengingat tidak aktif dan layar mengatakannya.
- [ ] **Step 4:** Commit "Tambah favorit, ulasan, pelaporan, dan pengingat janji".

### Task 14: Laporan klinik dan ekspor CSV

**Files:**
- Create: `supabase/migrations/20261210000800_reports.sql`, `lib/core/csv.dart`, `lib/features/clinic/report_screen.dart`
- Test: `supabase/tests/09_reports.test.sql`, `test/unit/csv_test.dart`

**Interfaces:**
- Produces: `clinic_report(p_from date, p_to date) returns table(doctor_id uuid, doctor_name text, total int, completed int, cancelled int, no_show int, paid_total bigint)`; `String toCsv(List<List<Object?>> rows)`.

- [ ] **Step 1:** Tulis tes gagal: angka cocok dengan data contoh, tagihan `void` tidak dihitung, batas tanggal WIB, klinik lain nol baris, klinik beku tetap mendapat angka; `toCsv([['dr. "A", Sp.A', '=1+1', -5]])` menghasilkan `"dr. ""A"", Sp.A",'=1+1,-5` (teks yang diawali `=`, `+`, `-`, `@` diberi awalan `'`; angka tidak).
- [ ] **Step 2:** Pasang `share_plus`, implementasi sampai lulus. Commit "Tambah laporan klinik dan ekspor CSV".

### Task 15: Hapus akun dan privasi

**Files:**
- Create: `supabase/migrations/20261210000900_delete_account.sql`, `lib/features/account/{privacy_screen,delete_account_screen}.dart`, `docs/PRIVACY.md`
- Test: `supabase/tests/10_delete_account.test.sql`, `test/widget/delete_account_test.dart`

**Interfaces:**
- Produces: `delete_my_account()`, hanya untuk peran `user`; mitra diarahkan menghubungi admin.

- [ ] **Step 1:** Tulis tes gagal: janji mendatang batal dan slotnya kosong; nama dan telepon pada janji serta tagihan menjadi "Akun dihapus" dan null; profil, data kesehatan, favorit, dan akun login hilang; rekam medis tetap terbaca penulisnya dengan nama saat kunjungan; pasien tidak bisa masuk kembali ke data lama dengan email sama.
- [ ] **Step 2:** Implementasi. Halaman privasi menjelaskan siapa membaca apa, dan bahwa pengelola database secara teknis bisa membukanya. Commit "Tambah hapus akun dan halaman privasi".

### Task 16: Uji menyeluruh, keamanan, dokumentasi, push

**Files:**
- Create: `test/integration/full_flow_test.dart`, `docs/SETUP.md`
- Modify: `README.md`, `docs/PRD.md`, `docs/ARCHITECTURE.md`, `docs/DESIGN_SYSTEM.md`, `docs/screenshots/*`
- Delete: `docs/SETUP_AND_SALES.md`, `docs/IMPLEMENTATION_PLAN.md`

- [ ] **Step 1:** Tes integrasi satu alur nyata: klinik daftar → admin setujui → dokter diundang dan disetujui → tamu lihat slot → user masuk dan booking → check-in → periksa → rekam medis → tagihan lunas → ulasan. Di setiap tahap, klien klinik dan admin mencoba membaca rekam medis dan mendapat nol baris.
- [ ] **Step 2:** Jalankan pemindaian keamanan otomatis pada perubahan branch; perbaiki semua temuan tinggi dan sedang, masing-masing dengan tes.
- [ ] **Step 3:** Jalankan aplikasi di emulator Android dan Chrome, jalani alur tiap peran, ambil screenshot baru. Periksa skala teks 2.0 dan mode gelap.
- [ ] **Step 4:** Tulis ulang dokumen. `SETUP.md` memuat proyek Supabase, `db push`, template email dan SMTP, OAuth Google beserta SHA-1, `make_admin.sql`, reset authenticator, backup manual terenkripsi, mengaktifkan proyek yang dijeda, kunci tanda tangan rilis, dan menonaktifkan proyek Firebase lama. README menyebut batasan yang diterima di spec §5 dan §8.
- [ ] **Step 5:** Jalankan `flutter analyze`, `flutter test --exclude-tags integration`, `flutter test --tags integration`, `npx supabase@3.5.0 test db`, `flutter build apk --release`, `flutter build web --release`. Pastikan `git grep -nE "service_role|sb_secret_" -- lib config` kosong.
- [ ] **Step 6:** Commit "Perbarui dokumentasi dan tes alur lengkap v3", lalu `git push -u origin development`. Jangan gabungkan ke `main`.
