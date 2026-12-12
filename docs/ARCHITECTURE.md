# Arsitektur — KlinikKu v2

## 1. Ringkasan

- **Client:** Flutter (Material 3), satu codebase Android / iOS / Web.
- **Backend:** Firebase Authentication + Cloud Firestore. Tidak ada server sendiri; keamanan sepenuhnya di
  `firestore.rules`.
- **State:** `provider` + satu `ChangeNotifier` (`Session`) untuk user & klinik aktif. Data daftar dibaca lewat
  `StreamBuilder` langsung dari repository (real-time, tanpa cache manual).
- **Multi-tenant:** semua data operasional berada di bawah `clinics/{clinicId}/...`, sehingga rules cukup
  memeriksa "apakah user anggota klinik ini & apa role-nya".

```mermaid
flowchart LR
  UI[Screens / Widgets] --> S[Session ChangeNotifier]
  UI --> R[ClinicRepository]
  S --> A[AuthRepository]
  A --> FA[(Firebase Auth)]
  A --> FS[(Firestore)]
  R --> FS
  R --> L[core/logic.dart\nfungsi murni + unit test]
  FS --- RULES{{firestore.rules\ntenant + role}}
```

## 2. Struktur folder

```
lib/
  main.dart                 // init Firebase + locale, runApp
  app.dart                  // MaterialApp, tema dari warna klinik, gerbang auth (AuthGate)
  core/
    logic.dart              // LOGIKA MURNI: slot, transisi status, total tagihan, format nomor (di-unit-test)
    format.dart             // format Rupiah & tanggal Indonesia
    validators.dart         // validasi form
    widgets.dart            // komponen UI bersama (StatusChip, EmptyView, AsyncList, dsb.)
  models/models.dart        // data class + fromDoc/toMap
  data/
    auth_repository.dart    // login, daftar klinik, daftar pasien via kode, profil
    clinic_repository.dart  // semua operasi Firestore per klinik (transaksi booking, antrean, tagihan)
  state/session.dart        // user + klinik aktif, refresh, logout
  features/
    auth/                   // login, daftar, lupa password, layar tanpa-klinik
    shell/                  // navigasi bawah sesuai role
    dashboard/              // dashboard staf + antrean hari ini
    appointments/           // daftar, booking, detail + aksi status
    patients/               // daftar, form, detail
    doctors/                // daftar, form + editor jadwal
    records/                // form SOAP, tampilan rekam medis
    billing/                // daftar tagihan, form tagihan, pembayaran
    settings/               // pengaturan klinik, layanan, anggota, profil
    patient/                // beranda pasien
test/
  logic_test.dart           // unit test logika murni
  app_flow_test.dart        // smoke test alur app dengan Firestore/Auth palsu (+ generator screenshot)
  rules/rules.test.mjs      // uji firestore.rules di Firebase Emulator
```

Aturan dependensi: `features → data/state → models/core`. `core/logic.dart` tidak mengimpor Flutter/Firebase
agar bisa di-test cepat.

## 3. Model data Firestore

```mermaid
erDiagram
  users ||--o| clinics : "clinicId"
  clinics ||--|| clinicCodes : "code"
  clinics ||--o{ patients : ""
  clinics ||--o{ doctors : ""
  clinics ||--o{ services : ""
  clinics ||--o{ appointments : ""
  clinics ||--o{ slots : "kunci anti double-booking"
  clinics ||--o{ records : ""
  clinics ||--o{ invoices : ""
  clinics ||--o{ counters : "antrean, RM, invoice"
  patients ||--o{ appointments : "patientId"
  doctors ||--o{ appointments : "doctorId"
  appointments ||--o| records : "appointmentId"
  appointments ||--o| invoices : "appointmentId"
```

| Path | Field penting |
|---|---|
| `users/{uid}` | name, email, phone, address, gender, birthDate, **clinicId**, **role**, createdAt |
| `clinics/{cid}` | name, address, phone, email, description, openingHours, slotMinutes, colorValue, code, ownerId |
| `clinicCodes/{CODE}` | clinicId |
| `clinics/{cid}/patients/{pid}` | mrn, name, phone, gender, birthDate, address, userId? (pid = uid jika punya akun) |
| `clinics/{cid}/doctors/{id}` | name, specialization, phone, email, bio, fee, active, schedule `{ "1": {"start":"08:00","end":"12:00"}, ... }` (1=Senin … 7=Minggu) |
| `clinics/{cid}/services/{id}` | name, price, active |
| `clinics/{cid}/appointments/{id}` | patientId, patientName, doctorId, doctorName, date `yyyy-MM-dd`, time `HH:mm`, status, complaint, queueNumber?, createdBy |
| `clinics/{cid}/slots/{doctorId_date_time}` | appointmentId |
| `clinics/{cid}/records/{id}` | appointmentId, patientId, doctorId, subjective, objective, assessment, plan, prescriptions[], notes, date |
| `clinics/{cid}/invoices/{id}` | number, appointmentId, patientId, patientName, items[{name,price,qty}], total, status, method, paidAt |
| `clinics/{cid}/counters/{key}` | value (key: `mrn`, `queue_yyyy-MM-dd`, `inv_yyyyMMdd`) |

Tanggal janji disimpan sebagai string `yyyy-MM-dd` + `HH:mm` (bukan Timestamp) agar tidak bergeser zona waktu
dan bisa dipakai sebagai kunci slot.

## 4. Alur utama

### 4.1 Booking (anti double-booking)

```mermaid
sequenceDiagram
  participant U as Pasien/Staf
  participant App
  participant FS as Firestore (transaksi)
  U->>App: pilih dokter, tanggal
  App->>FS: stream appointments(doctorId, date)
  App->>App: availableSlots(jadwal, durasi, terpakai, sekarang)
  U->>App: pilih slot + keluhan
  App->>FS: runTransaction
  FS-->>App: get slots/{doctor_date_time}
  alt slot sudah ada
    App-->>U: "Slot sudah diambil, pilih jam lain"
  else kosong
    App->>FS: set slots/{key}, set appointments/{id} (pending)
    App-->>U: Booking berhasil
  end
```

### 4.2 Hari pelayanan

```mermaid
flowchart LR
  P[pending] -->|staf konfirmasi| C[confirmed]
  P -->|batal| X[cancelled]
  C -->|check-in → nomor antrean| Q[checked_in]
  C -->|tidak datang| N[no_show]
  C -->|batal| X
  Q -->|dokter panggil| I[in_progress]
  I -->|simpan rekam medis| D[completed]
  D -->|buat tagihan| B[invoice unpaid] -->|bayar| PAID[paid]
```

`cancelled` dan `no_show` menghapus `slots/{key}` sehingga jam itu bisa dipesan lagi.

## 5. Tabel transisi status (sumber kebenaran: `core/logic.dart`)

| Dari | Boleh ke |
|---|---|
| pending | confirmed, cancelled |
| confirmed | checked_in, cancelled, no_show |
| checked_in | in_progress, cancelled |
| in_progress | completed |
| completed, cancelled, no_show | — (final) |

Pasien hanya boleh `pending/confirmed → cancelled` untuk janjinya sendiri (ditegakkan juga di rules).

## 6. Keamanan (ringkas `firestore.rules`)

- Default **deny**. Semua akses butuh login.
- `me()` = `users/{auth.uid}`; anggota klinik = `me().clinicId == cid`.
- Staf = role ∈ {owner, admin, receptionist, doctor}; manajer = {owner, admin}.
- User tidak bisa mengubah `role`/`clinicId` sendiri. Saat mendaftar hanya boleh role `patient`, atau `owner`
  bila di batch yang sama membuat klinik dengan `ownerId == uid` (`getAfter`).
- Manajer bisa mengubah role anggota kliniknya, tapi tidak bisa membuat/menurunkan `owner`.
- Pasien: baca/buat janji sendiri (`patientId == uid`, status `pending`), batalkan sendiri; baca rekam medis
  dan tagihan sendiri; tidak bisa membaca data pasien lain.
- Rekam medis: baca & tulis hanya doctor/admin/owner (+ pasien pemilik, baca saja). Resepsionis tidak bisa membaca.
- Tagihan: baca & tulis hanya receptionist/admin/owner (+ pasien pemilik, baca saja). Saat bayar, total tidak bisa diubah.
- Setiap janji baru wajib membuat dokumen kunci slot di transaksi yang sama (`existsAfter`), jadi double-booking ditolak di server, bukan hanya di aplikasi.
- Diuji: `test/rules/rules.test.mjs` (20 skenario, Firebase Emulator).

## 7. Keputusan & trade-off

| Keputusan | Alternatif | Alasan |
|---|---|---|
| Firebase tetap | Laravel API + MySQL | Proyek v1 sudah Firebase; tanpa server = biaya & ops minimal untuk dijual ke klinik kecil. Trade-off: logika bisnis kritis bergantung pada rules + transaksi client. |
| Subcollection per klinik | Field `clinicId` di koleksi global | Rules lebih sederhana & aman; query tidak perlu filter tenant. |
| `provider` + StreamBuilder | Riverpod/Bloc | Kurva belajar rendah, cukup untuk skala app ini. |
| Navigator biasa | go_router | Tidak ada deep link/web routing yang dibutuhkan di v2. |
| Kunci slot via dokumen | Query cek bentrok | Query tidak bisa dibaca di dalam transaksi client; dokumen kunci bisa. |
| Statistik dihitung di client per hari | Cloud Functions agregat | Tanpa biaya Functions (butuh paket Blaze). Batas: dashboard hanya hari ini. |
