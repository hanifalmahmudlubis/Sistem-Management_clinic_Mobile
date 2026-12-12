# Rencana Implementasi — KlinikKu v2

Dokumen ini dieksekusi berurutan. Tiap tugas kecil dan bisa diverifikasi. Status diperbarui saat dikerjakan.

Legenda: ✅ selesai & terverifikasi · ⚠️ selesai, verifikasi terbatas (lihat catatan) · ⏳ belum

## Fase 0 — Fondasi

| # | Tugas | File | Verifikasi | Status |
|---|---|---|---|---|
| 0.1 | Ganti nama paket → `klinikku`, perbarui dependency (firebase terbaru, provider, intl), hapus `flutter_spinkit`/`google_fonts` | `pubspec.yaml` | `flutter pub get` | ✅ |
| 0.2 | Samakan konfigurasi Android dengan template Flutter terbaru (Gradle KTS, Java 17, minSdk 23); `applicationId` tetap `com.example.projectcrudhanif` agar cocok dengan `google-services.json` | `android/**` | `flutter analyze`; build APK hanya di lokal | ⚠️ |
| 0.3 | Hapus kode v1 (`lib/screens`, `lib/services`, model lama) | `lib/**` | tidak ada import rusak | ✅ |

## Fase 1 — Inti (tanpa UI)

| # | Tugas | File | Verifikasi | Status |
|---|---|---|---|---|
| 1.1 | Logika murni: `availableSlots`, `canTransition`, `invoiceTotal`, `formatMrn`, `formatInvoiceNumber`, `generateClinicCode`, `slotKey`, `dateKey` | `lib/core/logic.dart` | `test/logic_test.dart` | ✅ |
| 1.2 | Format Rupiah/tanggal, validator form | `lib/core/format.dart`, `validators.dart` | test | ✅ |
| 1.3 | Model: AppUser, Clinic, Patient, Doctor, ServiceItem, Appointment, MedicalRecord, Invoice | `lib/models/models.dart` | analyze | ✅ |
| 1.4 | AuthRepository: login, daftar klinik (batch), daftar via kode (batch + nomor RM), reset password, update profil | `lib/data/auth_repository.dart` | analyze | ✅ |
| 1.5 | ClinicRepository: CRUD + transaksi booking, check-in antrean, nomor RM, nomor tagihan, simpan rekam medis + selesaikan janji | `lib/data/clinic_repository.dart` | analyze | ✅ |
| 1.6 | Session (`ChangeNotifier`) | `lib/state/session.dart` | analyze | ✅ |

## Fase 2 — UI

| # | Tugas | File | Status |
|---|---|---|---|
| 2.1 | Tema Material 3 minimalis (latar polos, kartu tanpa border, status = titik + teks), warna dari klinik, komponen bersama | `lib/app.dart`, `lib/core/widgets.dart` | ✅ |
| 2.2 | Auth: login, daftar pasien/staf (kode), daftar klinik, lupa password, layar tanpa-klinik | `features/auth/*` | ✅ |
| 2.3 | Shell navigasi per role | `features/shell/home_shell.dart` | ✅ |
| 2.4 | Dashboard staf + antrean hari ini | `features/dashboard/*` | ✅ |
| 2.5 | Janji temu: daftar per tanggal & status, booking slot, detail + aksi | `features/appointments/*` | ✅ |
| 2.6 | Pasien: daftar + cari, form walk-in, detail riwayat | `features/patients/*` | ✅ |
| 2.7 | Dokter: daftar, form + editor jadwal mingguan | `features/doctors/*` | ✅ |
| 2.8 | Rekam medis SOAP: form & tampilan | `features/records/*` | ✅ |
| 2.9 | Tagihan: daftar, buat dari janji, bayar | `features/billing/*` | ✅ |
| 2.10 | Pengaturan klinik (white-label), layanan, anggota & role, profil | `features/settings/*` | ✅ |
| 2.11 | Beranda pasien: janji saya, rekam medis saya, tagihan saya | `features/patient/*` | ✅ |
| 2.12 | Rombak minimalis: dashboard 1 kartu ringkas + banner konfirmasi bila perlu, booking dengan tombol tetap di bawah, beranda pasien tanpa header berat | `features/**` | ✅ |

## Fase 3 — Keamanan & rilis

| # | Tugas | File | Verifikasi | Status |
|---|---|---|---|---|
| 3.1 | Security rules tenant + role | `firestore.rules` | `test/rules/rules.test.mjs`, 20 skenario di Firebase Emulator | ✅ |
| 3.2 | Indeks komposit | `firestore.indexes.json` | — | ✅ |
| 3.3 | `firebase.json` mendaftarkan rules & indeks | `firebase.json` | — | ✅ |
| 3.4 | `flutter analyze` bersih, `flutter test` lulus (15 unit + 6 alur app), `flutter build web` sukses | `test/*` | dijalankan | ✅ |
| 3.5a | Screenshot otomatis dari test alur app | `docs/screenshots/*` | `SCREENSHOTS=1 flutter test test/app_flow_test.dart --update-goldens` | ✅ |
| 3.5 | README + panduan setup & penjualan | `README.md`, `docs/SETUP_AND_SALES.md` | — | ✅ |

## Catatan verifikasi

- Build APK/iOS **tidak** dijalankan di lingkungan pembuatan (akses `dl.google.com` untuk Android SDK diblokir).
  Wajib dicoba di mesin lokal: `flutter run`.
- Rules sudah diuji di emulator, tetapi belum di-deploy ke project Firebase sungguhan. Jalankan
  `firebase deploy --only firestore` sebelum dipakai (tanpa rules baru, aplikasi akan ditolak server).
- Tampilan diverifikasi lewat screenshot dari widget test (font Roboto bawaan Flutter), bukan dari perangkat fisik.
