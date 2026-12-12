# Setup & Penjualan ke Klinik

Ada dua cara menjual KlinikKu. Pilih sesuai kebutuhan klinik.

| | **A. SaaS bersama** (disarankan untuk awal) | **B. White-label per klinik** |
|---|---|---|
| Aplikasi | Satu aplikasi "KlinikKu" untuk semua klinik | Aplikasi bernama & berikon klinik sendiri |
| Firebase | Satu project, data dipisah per `clinics/{id}` | Satu project Firebase per klinik |
| Onboarding klinik | Klinik daftar sendiri di aplikasi (menit) | Anda build & rilis aplikasi (hari) |
| Biaya operasional | Rendah, satu tagihan Firebase | Naik per klinik |
| Cocok untuk | Klinik kecil–menengah, langganan bulanan | Jaringan klinik yang ingin brand sendiri |

## A. SaaS bersama

### Sekali saja (Anda sebagai penjual)

1. Buat project Firebase **milik Anda sendiri** (project `projectcrudhanif` di repo ini adalah project uji).
2. Aktifkan **Authentication → Email/Password** dan **Cloud Firestore** (region terdekat, mis. `asia-southeast2` Jakarta).
3. Hubungkan aplikasi ke project baru, yang menulis ulang `lib/firebase_options.dart` dan `google-services.json`:
   ```bash
   dart pub global activate flutterfire_cli
   flutterfire configure --project=<id-project-anda>
   ```
4. Ganti identitas aplikasi: `applicationId`/`namespace` di `android/app/build.gradle.kts` dan bundle id iOS,
   **sebelum** `flutterfire configure` agar file konfigurasi cocok.
5. Pasang rules & indeks: `firebase deploy --only firestore`.
6. Rilis ke Play Store / App Store (butuh akun developer Anda).

### Per klinik baru (5–10 menit, dilakukan klinik sendiri atau Anda bantu)

1. Pemilik klinik pasang aplikasi → **Daftarkan klinik baru** → isi nama, alamat, telepon.
2. **Lainnya → Pengaturan Klinik**: jam buka, deskripsi, warna tema, durasi slot.
3. **Lainnya → Layanan & Tarif**: sesuaikan daftar layanan (3 contoh dibuat otomatis).
4. **Lainnya → Dokter & Jadwal**: tambah dokter, jadwal mingguan, tarif konsultasi.
5. Bagikan **kode klinik** ke staf & pasien. Staf daftar dengan kode → Pemilik/Admin ubah perannya di
   **Lainnya → Anggota & Role**.

## B. White-label per klinik

Ulangi langkah A "Sekali saja" untuk tiap klinik dengan project Firebase, `applicationId`, nama aplikasi
(`android:label` di `AndroidManifest.xml`, `CFBundleDisplayName` di `ios/Runner/Info.plist`) dan ikon klinik itu.
Kode aplikasi tidak perlu diubah.

## Checklist sebelum produksi

- [ ] Rules ter-deploy, dan `npm --prefix test/rules test` lulus.
- [ ] Coba alur lengkap di perangkat nyata: daftar klinik → dokter → pasien daftar → booking → check-in →
      rekam medis → tagihan → bayar.
- [ ] Aktifkan **App Check** dan batasi API key di Google Cloud Console.
- [ ] Atur backup Firestore terjadwal (Firestore → Disaster recovery).
- [ ] Siapkan kebijakan privasi: aplikasi menyimpan **data kesehatan**. Pastikan sesuai UU No. 27/2022 tentang
      Pelindungan Data Pribadi dan aturan rekam medis yang berlaku untuk klinik Anda (konsultasikan dengan ahli hukum).

## Batasan versi ini (jujur ke calon pembeli)

- Belum ada integrasi BPJS / SATUSEHAT, notifikasi push/WhatsApp, cetak struk, atau laporan bulanan.
- Pencarian pasien memuat maks. 500 pasien terbaru per klinik (cukup untuk klinik kecil–menengah).
- Satu akun hanya tergabung di satu klinik.
