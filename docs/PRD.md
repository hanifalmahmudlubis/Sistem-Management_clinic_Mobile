# PRD — KlinikKu: Aplikasi Manajemen Klinik (Multi-Klinik / White-Label)

> Status: v2.0 (perombakan total dari v1 `projectcrudhanif`)
> Target: dapat dijual ke klinik mana pun (klinik umum, gigi, kecantikan, bidan, fisioterapi, hewan) tanpa mengubah kode.

## 1. Masalah

Aplikasi v1 hanya untuk satu klinik, peran cuma `user`/`admin`, tidak ada aturan keamanan Firestore, jadwal dokter
tidak dipakai saat booking (bisa double-booking), tidak ada antrean, rekam medis tidak punya UI, dan tidak ada
pembayaran. Tidak layak dijual.

## 2. Tujuan produk

1. **Satu aplikasi, banyak klinik.** Setiap klinik adalah *tenant* terpisah; data antar-klinik tidak bisa saling dibaca.
2. **Self-service onboarding.** Pemilik klinik mendaftar → klinik langsung aktif → dapat **kode klinik** 6 karakter
   untuk dibagikan ke staf dan pasien.
3. **Alur klinik lengkap:** booking → konfirmasi → check-in (nomor antrean) → pemeriksaan (rekam medis SOAP) →
   tagihan → pembayaran.
4. **White-label ringan:** nama, kontak, jam buka, warna tema aplikasi, durasi slot diatur per klinik dari aplikasi.

### Bukan tujuan v2 (sengaja ditunda)

- Integrasi BPJS / SATUSEHAT, menautkan akun dokter ke profil dokter (filter "pasien saya"), payment gateway, notifikasi push/WhatsApp, upload foto/logo (butuh Firebase Storage
  berbayar), laporan PDF, multi-cabang per klinik. Dicatat di §8.

## 3. Peran (role)

| Role | Siapa | Hak utama |
|---|---|---|
| `owner` | Pemilik klinik (yang mendaftarkan klinik) | Semua hak admin + tidak bisa diturunkan |
| `admin` | Manajer klinik | Pengaturan klinik, dokter, layanan & tarif, anggota/role, semua data |
| `receptionist` | Resepsionis / kasir | Pasien, janji temu, antrean, tagihan & pembayaran |
| `doctor` | Dokter | Antrean & janji temu, rekam medis (SOAP + resep) |
| `patient` | Pasien | Booking online, lihat/batalkan janji sendiri, lihat rekam medis & tagihan sendiri |

Akun baru yang bergabung dengan kode klinik selalu menjadi `patient`. Owner/admin menaikkan role staf di menu
**Anggota**. Ini mencegah orang luar mengangkat dirinya sendiri menjadi staf.

## 4. Fitur & acceptance criteria

### 4.1 Autentikasi & onboarding
- Login email/password, lupa password (email reset dari Firebase).
- **Daftar klinik baru**: data pemilik + nama klinik → membuat `clinics/{id}`, `clinicCodes/{code}`, `users/{uid}`
  (role `owner`) dalam satu *batch* atomik.
- **Daftar sebagai pasien/staf**: data diri + kode klinik → kode divalidasi → `users/{uid}` (role `patient`) +
  `clinics/{id}/patients/{uid}` (nomor RM otomatis).
- Akun tanpa klinik (mis. data rusak) diarahkan ke layar "Gabung / Buat klinik", bukan crash.

### 4.2 Dashboard staf
- Kartu: janji hari ini, menunggu konfirmasi, sedang antre, pendapatan hari ini (tagihan lunas).
- Daftar antrean hari ini, urut nomor antrean, aksi cepat sesuai status.

### 4.3 Dokter & jadwal
- CRUD dokter: nama, spesialisasi, telepon, email, bio, tarif konsultasi, aktif/nonaktif.
- Jadwal mingguan: per hari, jam mulai–selesai (boleh kosong = libur). Slot dibangkitkan otomatis dari
  durasi slot klinik (default 30 menit).
- Dokter nonaktif tidak muncul di booking.

### 4.4 Janji temu & antrean
- Booking: pilih dokter → tanggal (maks 30 hari ke depan) → slot yang **masih tersedia** → keluhan.
- **Anti double-booking**: slot dikunci dengan dokumen `slots/{doctorId_tanggal_jam}` di dalam transaksi.
  Dua orang memilih slot sama → yang kedua mendapat pesan "slot sudah diambil".
- Slot yang sudah lewat (hari ini) tidak ditampilkan.
- Status: `pending → confirmed → checked_in → in_progress → completed`; cabang `cancelled` dan `no_show`.
  Transisi di luar tabel ditolak (lihat ARCHITECTURE §5).
- Check-in memberi **nomor antrean harian** (counter per tanggal, transaksi).
- Batal/no-show melepas kunci slot.
- Pasien hanya bisa membatalkan janji miliknya yang berstatus `pending`/`confirmed`.
- Staf bisa membuat janji untuk pasien walk-in.

### 4.5 Pasien
- Daftar + pencarian (nama, no. RM, telepon). Tambah pasien walk-in tanpa akun.
- Resepsionis tidak dapat membaca isi rekam medis; dokter tidak melihat tagihan (pembatasan di rules + UI).
- Detail: identitas, riwayat janji, rekam medis, tagihan.
- Nomor RM otomatis `RM-000001` per klinik (counter transaksi).

### 4.6 Rekam medis (EMR sederhana, format SOAP)
- Dibuat dokter/admin dari janji temu yang sedang diperiksa: Subjective, Objective, Assessment (diagnosis),
  Plan, resep (daftar baris obat), catatan.
- Menyimpan rekam medis otomatis menyelesaikan janji temu (`completed`).
- Pasien bisa membaca rekam medisnya sendiri (read-only).

### 4.7 Layanan, tagihan & pembayaran
- Master layanan/tarif (mis. "Konsultasi Umum", "Cabut Gigi") + aktif/nonaktif.
- Tagihan dari janji temu: tarif dokter otomatis + layanan tambahan + jumlah; total dihitung ulang di aplikasi.
- Status `unpaid → paid` dengan metode (tunai, transfer, QRIS, debit, asuransi). Nomor tagihan `INV-YYYYMMDD-NNN`.

### 4.8 Pengaturan klinik (white-label)
- Nama, alamat, telepon, email, deskripsi, jam operasional, durasi slot, **warna tema** (8 pilihan) → seluruh
  aplikasi berganti warna untuk klinik itu.
- Lihat & bagikan kode klinik, buat ulang kode.
- Anggota: ubah role (`patient/receptionist/doctor/admin`).

### 4.9 Profil
- Ubah nama, telepon, alamat, jenis kelamin, tanggal lahir. Logout.

## 5. Kebutuhan non-fungsional
- **Keamanan:** Firestore Security Rules berbasis tenant + role (deny by default). Validasi di form *dan* di rules.
- **Konsistensi:** booking, check-in, nomor RM, nomor tagihan memakai transaksi Firestore.
- **UX:** Material 3, bahasa Indonesia, state loading/kosong/error di setiap daftar, bisa dipakai satu tangan.
- **Kinerja:** query dibatasi per tanggal / per pasien; indeks komposit disediakan di `firestore.indexes.json`.
- **Kualitas:** logika murni (slot, transisi status, total tagihan, format) punya unit test.

## 6. Metrik keberhasilan (untuk penjualan)
- Klinik baru aktif < 3 menit setelah instal.
- 0 kasus double-booking.
- Alur pasien datang → bayar selesai di aplikasi tanpa kertas.

## 7. Risiko & asumsi
- **Asumsi:** satu akun = satu klinik. Dokter yang praktik di 2 klinik butuh 2 akun (dicatat sebagai batasan).
- **Risiko privasi:** rekam medis adalah data sensitif. Rules membatasi akses; klinik tetap wajib mengikuti
  regulasi (Permenkes 24/2022 tentang Rekam Medis Elektronik) — aplikasi ini **belum** tersertifikasi untuk itu.
- **Risiko biaya:** rules memakai `get()` (biaya baca tambahan per request). Wajar sampai skala ratusan klinik.

## 8. Backlog v3
Notifikasi (FCM/WhatsApp), upload logo & lampiran (Storage), laporan & export PDF/Excel, payment gateway,
SATUSEHAT, multi-cabang, langganan/billing SaaS per klinik, Cloud Functions untuk statistik agregat, mode offline.
