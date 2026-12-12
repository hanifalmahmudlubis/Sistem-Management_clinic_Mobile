# PRD: KlinikKu v3

> Status: v3, branch `development`. Spesifikasi lengkap dan alasan keputusan: `docs/SPESIFIKASI.md`.
> Arsitektur: `docs/ARCHITECTURE.md`. Privasi: `docs/PRIVACY.md`. Pemasangan: `docs/SETUP.md`.

## 1. Masalah

Warga Medan yang mencari klinik harus menelepon satu per satu, tidak tahu slot kosong, dan tidak bisa memantau antrean. Klinik kecil
mencatat janji di kertas atau chat, sehingga terjadi dobel jadwal, pasien tak hadir tanpa kabar, dan tagihan tak tercatat. Aplikasi
v2 melayani satu klinik saja (pasien harus punya kode klinik dan login lebih dulu) dan tidak bisa dipakai masyarakat umum.

## 2. Tujuan

1. Orang tanpa akun bisa melihat klinik, dokter, dan slot kosong.
2. User baru bisa dari "Buat janji" sampai janji tersimpan **tanpa membuat password** (Google atau kode 6 angka lewat email).
3. Klinik yang belum disetujui admin tidak pernah tampil sebagai klinik terverifikasi dan tidak bisa menerima janji.
4. Rekam medis hanya terbaca oleh dokter penulisnya dan pasiennya; dibuktikan tes di database.
5. Tidak ada dua orang yang mendapat slot yang sama.
6. Semua berjalan tanpa biaya bulanan.

Dianggap gagal bila klinik palsu bisa menerima pasien, petugas klinik atau admin bisa membaca rekam medis lewat aplikasi, atau dua
orang mendapat slot yang sama.

## 3. Pengguna

| Peran | Kebutuhan utama |
|---|---|
| Tamu / pasien | menemukan klinik terpercaya, memesan, tahu giliran, menyimpan hasil periksa |
| Klinik | tampil terverifikasi, mengatur dokter dan jadwal, menerima dan mendaftarkan kedatangan pasien, menagih, melihat laporan |
| Dokter | melihat antrean sendiri, memanggil pasien, menulis rekam medis yang hanya ia dan pasien baca |
| Admin (pemilik proyek) | memeriksa klinik dan dokter, membekukan yang bermasalah, menindak laporan, meninjau log |

## 4. Fitur

Ringkasan per peran ada di README. Aturan penting:

* **Booking:** slot dari jadwal mingguan dokter (durasi default 30 menit), sampai 30 hari ke depan, anti dobel dijamin exclusion constraint (rentang waktu tumpang tindih) di
  database. Maksimal 3 janji mendatang per user dan 1 janji per klinik per hari. Batal atau ubah jadwal sampai 2 jam sebelum mulai,
  maksimal 2 kali ubah.
* **Dokter:** mengubah nama, spesialisasi, atau SIP dokter yang sudah disetujui mengembalikannya ke `pending` (diperiksa ulang admin); tarif, bio, dan durasi tidak.
* **Antrean:** check-in dengan kode booking atau QR pada hari janji memberi nomor antrean per dokter per hari; pasien melihat nomor, yang sedang
  diperiksa, dan sisa di depannya tanpa nama pasien lain. Pasien datang langsung dilayani tanpa mengambil slot; hanya kode pasien (sekali
  pakai, 10 menit) yang menautkannya ke akun.
* **Verifikasi klinik:** data izin, NIB, SIP penanggung jawab, alamat, kecamatan, telepon; admin wajib mencentang empat pemeriksaan
  (izin, NIB di OSS, SIP, telepon ke nomor dari sumber lain). Perubahan data penting setelah disetujui berupa usulan yang diputuskan admin.
* **Rekam medis:** SOAP + resep + catatan untuk pasien; terkirim tidak bisa diubah (koreksi lewat catatan tambahan); resep bisa dicetak PDF.
* **Tagihan:** catatan pembayaran di klinik (tunai, transfer, QRIS milik klinik, debit); total dihitung database; lunas tidak bisa diubah; salah catat dibatalkan dengan alasan.
* **Ulasan dan laporan pengguna:** satu ulasan per janji selesai, nama disamarkan; klinik membalas; admin menyembunyikan.
* **Laporan klinik:** per rentang tanggal WIB: janji, selesai, batal, tidak hadir, belum selesai, pendapatan lunas per dokter; ekspor CSV.
* **Pengingat:** notifikasi lokal H-1 pukul 18.00 dan 2 jam sebelum janji.
* **Hapus akun pasien:** data kontak dianonimkan, janji mendatang dibatalkan, rekam medis tetap pada dokter penulis.

## 5. Di luar cakupan

Booking untuk keluarga, chat dokter, pembayaran online, integrasi BPJS, unggah dokumen izin, klinik di luar Kota Medan, multi-cabang,
push notification server, pemindahan data Firebase v2, tema per klinik, akun petugas terpisah, enkripsi ujung ke ujung.

## 6. Kriteria penerimaan

* `flutter analyze` bersih; `flutter test --exclude-tags integration`, `flutter test --tags integration`, `supabase test db`, dan `node --test "tool/*.test.mjs"` lulus.
* Tes alur lengkap: klinik daftar, admin setujui, dokter diundang dan disetujui, tamu melihat slot, user booking (dua pemesan: satu `slot_taken`), check-in,
  pemeriksaan, rekam medis dibaca pasien, tagihan lunas, ulasan, klinik dibekukan; klinik dan admin selalu membaca nol rekam medis.
* Build APK dan web berhasil. Aplikasi memuat satu URL dan kunci publik Supabase; tidak ada kunci `service_role` di aplikasi atau repo.

## 7. Risiko dan batasan

Lihat "Batasan yang diterima" di README. Risiko terbesar: klinik palsu yang lolos pemeriksaan manual, dan pemilik proyek yang bisa
membuka database. Penanggulangan: pemeriksaan empat centang, laporan pengguna, pembekuan cepat, dan log tindakan yang tidak bisa diubah.
