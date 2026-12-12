# Arsitektur: KlinikKu v3

## 1. Gambaran

Satu aplikasi Flutter untuk semua peran, berbicara langsung ke Supabase (PostgreSQL + Auth + Realtime) lewat PostgREST dan RPC.
Tidak ada server sendiri. **Seluruh aturan akses dan perubahan status ada di database**: tabel dilindungi RLS (default tolak),
tulis lewat fungsi `security definer`, dan layar hanya mencerminkan aturan itu.

```mermaid
flowchart LR
  subgraph Klien["Flutter (Android, web)"]
    UI[features/*] --> Repo[data/* repositori]
    Repo --> SDK[supabase_flutter]
    UI --> Sess[state/Session + router gerbang]
    UI --> Rem[core/reminders: notifikasi lokal]
  end
  SDK -->|HTTPS REST/RPC, JWT| API[PostgREST]
  SDK -->|WebSocket| RT[Realtime]
  SDK -->|OTP, password, TOTP| Auth[GoTrue / Auth]
  API --> DB[(PostgreSQL: RLS + fungsi definer)]
  RT --> DB
  Auth --> DB
  Cron[pg_cron 01.00 WIB] --> DB
  Auth -->|SMTP sendiri| Mail[(Penyedia email gratis)]
```

Kunci yang ada di aplikasi hanya URL dan **anon key** (lewat `--dart-define-from-file`, tidak di-commit) serta Google web client ID.
Kunci `service_role` tidak pernah dipakai di aplikasi, repo, maupun tes.

## 2. Lapisan klien

* `lib/data/*`: satu repositori abstrak per area (katalog, pasien, klinik, dokter, admin, auth) dengan implementasi Supabase; tes memakai fake di `test/fakes`.
  Satu-satunya tempat yang memanggil Supabase. Galat dipetakan ke pesan Indonesia lewat `core/errors.dart`.
* `lib/state/session.dart`: tahap sesi (tamu, perlu profil, perlu daftar/tantangan MFA, siap) dan peran. `router.dart` (go_router) memakainya sebagai gerbang;
  gerbang di layar hanya kenyamanan, penjaga sebenarnya di database.
* `lib/core`: tema (`docs/DESIGN_SYSTEM.md`), `wib.dart` (semua jam ditampilkan WIB), validator, logika murni (slot, tagihan, laporan, CSV), pengingat.
* `lib/features`: layar per area, dibagi per peran. Tab dan navigasi menyesuaikan peran (pasien, mitra klinik, dokter, admin).

## 3. Login dan tingkat jaminan

| Peran | Metode | Syarat di database |
|---|---|---|
| User | Google atau kode email 6 angka (tanpa password) | sesi apa pun yang valid |
| Klinik, dokter, admin | email + password (min. 12) lalu TOTP | sesi `aal2` dengan metode `password` dan `totp`; jika tidak, nol baris atau `forbidden` |

Fungsi `private.is_strong()` memeriksa `aal` dan `amr` pada JWT. Kode email tidak pernah cukup untuk peran mitra (diuji, termasuk skenario pre-hijack).

## 4. Model data (ringkas)

| Kelompok | Tabel | Catatan |
|---|---|---|
| Identitas | `profiles` (peran, nama, telepon, persetujuan), `audit_logs` | peran tak bisa diubah pemilik akun; log hanya bisa ditambah |
| Katalog | `specialties`, `clinics`, `clinic_licenses`, `doctors`, `doctor_licenses`, `doctor_sessions`, `directory_clinics` | data izin terpisah dari data publik klinik |
| Verifikasi | `clinic_changes`, `clinic_checks`, `doctor_invites`, `invite_attempts` | kode undangan hanya disimpan sebagai hash |
| Janji | `appointments`, `appointment_notes` (keluhan), `health_profiles`, `doctor_time_off`, `queue_states`, `patient_codes`, `notifications` | keluhan di tabel terpisah karena RLS per baris |
| Rekam dan tagihan | `medical_records`, `record_addenda`, `services`, `invoices`, `invoice_items`, `invoice_counters` | rekam tak bisa diubah/dihapus |
| Keterlibatan | `favorites`, `reviews`, `abuse_reports` | kolom identitas ulasan tak terbaca tamu |

Fungsi publik (RPC) utama: `book`, `reschedule`, `cancel_my_appointment`, `available_slots`, `check_in`, `add_walk_in`, `call_next`, `skip_patient`,
`submit_record`, `create_invoice`, `pay_invoice`, `void_invoice`, `start_clinic`, `save_clinic_draft`, `submit_clinic`, `decide_clinic`, `decide_doctor`,
`suspend_clinic`, `add_review`, `clinic_report`, `delete_my_account`, dan lain-lain (daftar penuh di `supabase/migrations`).

## 5. Matriks peran dan akses (ringkas)

| Data | Tamu | Pasien | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| Klinik/dokter disetujui, slot terisi (tanpa nama) | baca | baca | baca/ubah | baca | baca |
| Data izin klinik, SIP | – | – | miliknya | miliknya | baca/putuskan |
| Nama, telepon, status janji | – | miliknya | klinik ybs. (selama disetujui) | janji miliknya | – |
| Keluhan, profil kesehatan | – | miliknya | – | pada janjinya, sampai 24 jam setelah selesai | – |
| Rekam medis | – | miliknya | – | **hanya penulisnya** | – |
| Tagihan | – | miliknya | klinik ybs. | – | – |
| Ulasan | baca (nama samar) | tulis | balas | baca | sembunyikan |

Versi lengkap dan batas jujurnya: spesifikasi §5 dan `docs/PRIVACY.md`. Matriks diuji sel demi sel di beberapa berkas pgTAP (`01`, `02`, `04`, `06`, `07`, `08`, dan lainnya di `supabase/tests`; `07_privacy_matrix.test.sql` yang utama).

## 6. Alur booking

```mermaid
sequenceDiagram
  actor U as User
  participant A as Aplikasi
  participant DB as PostgreSQL
  actor C as Klinik
  actor D as Dokter
  U->>A: pilih dokter dan tanggal
  A->>DB: available_slots(dokter, tanggal) (boleh anon)
  DB-->>A: slot kosong (tanpa nama)
  U->>A: pilih slot, tulis keluhan
  A->>DB: book(dokter, mulai, keluhan)
  Note over DB: kunci dokter, batas 3 janji dan 1/klinik/hari,<br/>exclusion constraint rentang waktu tumpang tindih
  alt slot masih bebas
    DB-->>A: id janji (uuid); kode booking dibaca terpisah
  else sudah diambil
    DB-->>A: slot_taken
  end
  U->>C: datang, tunjukkan kode/QR
  C->>DB: check_in(kode) (hari janji WIB)
  DB-->>A: nomor antrean (realtime)
  D->>DB: call_next()
  D->>DB: submit_record(janji, SOAP, resep)
  DB-->>U: rekam medis di Riwayat; janji selesai
  C->>DB: create_invoice, pay_invoice
  U->>DB: add_review (janji selesai)
```

## 7. Status verifikasi klinik

```mermaid
stateDiagram-v2
  [*] --> draft: start_clinic
  draft --> submitted: submit_clinic
  submitted --> approved: decide_clinic (4 centang)
  submitted --> needs_revision: decide_clinic + alasan
  needs_revision --> submitted: submit_clinic
  submitted --> rejected: decide_clinic + alasan
  approved --> suspended: suspend_clinic + alasan (janji mendatang dibatalkan)
  suspended --> approved: reactivate_clinic
  rejected --> [*]
```

Dokter punya alur serupa yang lebih pendek: `pending` lalu `approved` atau `rejected`. Mengubah data penting klinik yang sudah disetujui
dikirim sebagai `clinic_changes` dan diputuskan admin; izin atau SIP kedaluwarsa membuat klinik/dokter otomatis tidak bisa dipesan.

## 8. Waktu (WIB)

Database menyimpan `timestamptz` (UTC). Semua "hari" bisnis (check-in hanya pada hari janji, antrean per hari, laporan, batas pembatalan malam hari,
pembersihan) dihitung menurut Asia/Jakarta, di database (`private.today()`, `wib_date`, `wib_ts`) dan di klien (`core/wib.dart`, dibulatkan ke hari WIB, bukan zona perangkat).
Jam sistem database dapat dimajukan dalam tes lewat `tests.set_clock`.

## 9. Pekerjaan terjadwal

`private.nightly_cleanup()` dijadwalkan lewat `pg_cron` (`cron.schedule('klinikku-nightly-cleanup', '0 18 * * *', ...)` = 01.00 WIB) di migrasi `...0500_appointments.sql`:
janji terkonfirmasi yang lewat hari menjadi tidak hadir, check-in yang tidak selesai dibatalkan, antrean hari lalu dan kode pasien kedaluwarsa dibersihkan.
Migrasi membuat ekstensi `pg_cron`; ketersediaannya di proyek hosted paket gratis lihat `docs/SETUP.md` (bagian pg_cron).

## 10. Pertimbangan paket gratis

* Database 500 MB, 200 koneksi realtime serentak, 50.000 user aktif/bulan, egress 5 GB; data klinik kecil muat jauh di bawahnya.
* Realtime hanya untuk `appointments`, `queue_states`, `notifications`, tunduk RLS. Tanpa Storage dan Edge Functions (tanpa unggah file).
* Proyek dijeda setelah 1 minggu tanpa aktivitas dan tidak ada backup otomatis: backup manual dan cara membangunkan ada di `docs/SETUP.md`.
* Peta dan pencarian tidak memakai API berbayar: tombol peta membuka aplikasi peta; direktori OSM diimpor sekali ke SQL.

## 11. Pengujian

| Lapisan | Tempat | Isi |
|---|---|---|
| Database (pgTAP) | `supabase/tests` | matriks akses, verifikasi, booking dan antrean, tagihan, laporan, hapus akun, hak eksekusi fungsi |
| Unit dan widget | `test/unit`, `test/widget` | logika murni, layar dengan fake, overflow 360 px dan skala teks 2.0 |
| Integrasi | `test/integration` | terhadap Supabase lokal: login, booking serentak, operasional, ruang kerja dokter, ulasan, hapus akun, alur lengkap |
| Skrip | `tool/import_osm.test.mjs` | filter dan SQL impor OSM |

Perintah lengkap ada di README.
