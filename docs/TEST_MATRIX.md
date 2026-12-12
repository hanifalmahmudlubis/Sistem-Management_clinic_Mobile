# Matriks tes per peran dan fitur

Peta fitur (spec §10 dan kode) terhadap lima peran, dengan tes yang membuktikan tiap sel. Disusun dari graf graphify
dan pembacaan berkas tes. Sumber aturan: matriks akses spec §5 (`docs/SPESIFIKASI.md`).

## Cara membaca

* Isi sel: `ya` diizinkan, `ya*` diizinkan terbatas (hanya data miliknya, hanya dalam jendela waktu, atau hanya pada
  keadaan tertentu), `tolak` harus ditolak. Sesudahnya rujukan `berkas:baris` tes yang membuktikannya.
* `00`-`18` = `supabase/tests/<nomor>_*.sql` (pgTAP, tingkat database). `w/<nama>` = `test/widget/<nama>_test.dart`.
  `i/<nama>` = `test/integration/<nama>_test.dart` (Auth dan PostgREST sungguhan).
* Peran klinik, dokter, admin berarti sesi kuat (password + authenticator). "User" termasuk pemohon klinik dan calon
  dokter yang perannya belum berubah.
* "Tolak" untuk penulisan langsung ke tabel sering dibuktikan oleh inventaris hak di berkas 18: hak tulis baru pada
  tabel, kolom, atau fungsi tamu membuat tes itu gagal.
* Sel baru terisi bukan berarti semua kombinasi masukan diuji; artinya ada minimal satu tes yang gagal bila aturan
  peran pada sel itu dilanggar atau alurnya rusak.
* Nomor baris berlaku pada saat matriks dibuat.

## Ringkasan

| | Sel |
|---|---|
| Total (operasi x 5 peran) | 435 |
| Sudah punya tes sebelum tahap 5 | 250 |
| Sebelumnya `BELUM` | 185 |
| Punya tes sekarang | 435 |

Bug yang ditemukan saat mengisi celah: klinik yang izinnya kedaluwarsa tidak bisa membaca ulasannya sendiri (layar
"Ulasan pasien" kosong) padahal balasan masih diterima. Diperbaiki di migrasi `20261212000100_reviews_read_owner.sql`;
tesnya `15:91`.

## Menjalankan

```bash
npx supabase@3.5.0 db reset
flutter test --tags integration
npx supabase@3.5.0 test db
flutter test --exclude-tags integration
```

## Matriks

### Akun dan profil

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R profil sendiri | tolak 01:82 | ya 01:63 | ya 01:67 | ya 16:125 | ya 01:70 |
| R profil orang lain (admin hanya profil mitra) | tolak 01:82 | tolak 01:63 | tolak 15:148 | tolak 16:125 | ya* 01:75 01:77 |
| C/U lengkapi profil pasien (complete_profile) | tolak 01:57 | ya 01:46 14:34 w/auth:179 i/auth:36 | tolak 03:72 w/account:108 | tolak 03:78 | tolak 17:89 |
| U peran (selalu ditolak) | tolak 01:33 | tolak 01:18 | tolak 01:26 | tolak 18:27 | tolak 01:30 |
| D hapus akun (delete_my_account) | tolak 12:87 | ya 12:110 i/delete_account:132 w/delete_account:74 | tolak 12:90 w/delete_account:178 | tolak 12:92 | tolak 12:94 |

### Katalog (cari, detail, direktori)

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R klinik approved, cari, filter, urut | ya 02:12 02:158 w/browse:12 | ya 02:45 | ya 02:186 | ya 16:143 | ya 03:163 |
| R dokter approved, jadwal, slot kosong | ya 04:100 02:139 w/browse:113 | ya 04:186 w/booking:28 | ya 04:93 | ya 16:27 w/doctor:601 | ya 17:140 |
| R spesialisasi | ya 02:17 18:53 | ya 18:22 02:17 | ya 03:459 | ya 16:144 | ya 17:141 |
| C/U/D spesialisasi (selalu ditolak) | tolak 18:19 | tolak 14:91 18:27 | tolak 15:67 18:27 | tolak 18:27 | tolak 17:68 18:27 |
| R direktori OpenStreetMap | ya 02:148 w/browse:41 | ya 12:273 | ya 15:144 | ya 16:145 | ya 12:267 |
| Aksi sembunyikan entri direktori (SQL/RPC, tanpa layar) | tolak 12:251 | tolak 14:143 | tolak 12:255 | tolak 16:148 | ya 12:242 12:259 |
| D/U direktori langsung (selalu ditolak) | tolak 18:19 | tolak 18:27 | tolak 18:27 | tolak 18:27 | tolak 17:66 18:27 |

### Favorit

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C/R/D favorit sendiri (maks. 100) | tolak 10:222 w/engagement:94 | ya 10:204 10:226 14:160 w/engagement:111 i/direct_writes:88 | tolak 10:220 | tolak 16:65 | tolak 17:73 |

### Ulasan

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R ulasan klinik (nama disamarkan) | ya 10:121 w/engagement:66 | ya 10:138 | ya 10:147 15:91 | ya 16:146 | ya 10:186 |
| C tulis ulasan (add_review) | tolak 02:276 18:47 10:72 | ya 10:96 10:98 w/engagement:165 i/engagement:127 | tolak 15:75 | tolak 16:93 | tolak 17:145 |
| Aksi balas ulasan (sekali) | tolak 02:276 18:47 | tolak 10:167 | ya 10:158 10:160 w/engagement:312 | tolak 16:89 | tolak 17:111 |
| Aksi sembunyikan ulasan | tolak 02:276 18:47 | tolak 10:177 | tolak 10:149 | tolak 16:108 | ya 10:183 w/engagement:361 |
| U/D ulasan langsung (selalu ditolak) | tolak 10:56 18:59 | tolak 10:142 | tolak 10:146 15:63 | tolak 10:56 16:66 | tolak 10:56 17:62 |

### Laporan pengguna

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C lapor klinik/ulasan | tolak 10:232 w/engagement:94 | ya 10:244 w/engagement:124 w/engagement:152 | tolak 10:254 | tolak 10:257 | tolak 10:259 |
| R laporan | tolak 10:267 | ya* 10:248 10:251 | tolak 10:253 | tolak 10:256 | ya 10:260 w/engagement:361 |
| Aksi tindak/tutup laporan | tolak 02:276 18:47 | tolak 10:286 | tolak 15:71 | tolak 16:106 | ya 10:302 13:91 w/engagement:361 |
| U/D laporan langsung (selalu ditolak) | tolak 10:56 | tolak 14:111 | tolak 15:65 | tolak 10:56 18:27 | tolak 17:65 |

### Pendaftaran dan data klinik

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C daftarkan klinik (start/simpan/ajukan) | tolak 02:276 18:47 w/clinic_onboarding:285 | ya* 03:63 03:151 14:136 w/clinic_onboarding:108 i/full_flow:210 | tolak 03:344 | tolak 03:59 | tolak 17:86 |
| R status, alasan, data izin klinik | tolak 02:21 | ya* 03:197 02:133 | ya 02:66 03:168 w/clinic_onboarding:177 | tolak 02:130 | ya 03:163 03:319 |
| C/U/D data izin atau status langsung (selalu ditolak) | tolak 18:19 | tolak 03:141 14:89 | tolak 02:104 15:46 | tolak 18:27 | tolak 17:56 17:57 |
| U deskripsi dan jam buka | tolak 18:55 | tolak 14:83 | ya 02:86 02:71 w/clinic_onboarding:328 w/clinic_onboarding:205 i/direct_writes:108 | tolak 16:47 | tolak 17:51 |
| D klinik (selalu ditolak) | tolak 18:19 | tolak 14:84 | tolak 15:40 | tolak 18:27 | tolak 17:53 |
| C usulan perubahan data terverifikasi | tolak 02:276 18:47 | tolak 14:135 | ya 03:350 03:298 w/clinic_onboarding:235 | tolak 16:86 | tolak 17:113 |
| R usulan perubahan | tolak 18:22 | tolak 14:167 | ya 03:356 03:358 | tolak 16:129 | ya 17:32 w/admin:282 |
| Aksi putuskan usulan | tolak 02:276 18:47 | tolak 14:169 | tolak 03:599 | tolak 16:131 | ya 03:366 03:382 w/admin:298 |
| U/D usulan langsung (selalu ditolak) | tolak 18:19 | tolak 18:27 | tolak 15:49 | tolak 18:27 | tolak 17:59 |

### Dokter, jadwal, cuti, layanan

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C dokter (add_doctor) | tolak 02:276 18:47 | tolak 14:127 | ya 03:459 03:463 w/clinic_ops:987 | tolak 16:78 | tolak 17:83 |
| R SIP dan email dokter | tolak 02:22 | tolak 02:133 | ya 02:69 | ya* 02:128 | ya 03:541 |
| U dokter (update_doctor) | tolak 02:276 18:47 | tolak 14:129 | ya 03:560 03:468 w/clinic_ops:929 | tolak 16:80 | tolak 17:115 |
| Aksi nonaktifkan/aktifkan dokter | tolak 02:276 18:47 | tolak 14:131 | ya 03:577 06:159 w/clinic_ops:1003 | tolak 16:82 | tolak 17:117 |
| D/C/U baris dokter langsung (selalu ditolak) | tolak 18:19 | tolak 14:87 | tolak 02:103 15:43 | tolak 16:44 | tolak 17:55 |
| C kode undangan dokter | tolak 02:276 18:47 | tolak 14:133 | ya 03:473 03:466 w/clinic_onboarding:315 | tolak 16:84 | tolak 17:119 |
| Aksi terima undangan | tolak 02:276 18:47 | ya* 03:504 03:501 w/clinic_onboarding:301 i/full_flow:210 | tolak 15:77 | tolak 16:102 | tolak 17:87 |
| C/U/D jadwal (save_doctor_sessions) | tolak 18:56 18:47 | tolak 04:85 14:88 | ya 04:51 04:79 06:74 w/sessions_editor:35 w/clinic_ops:1024 | tolak 16:39 | tolak 17:121 |
| C cuti (add_time_off) dan bentrok | tolak 02:276 18:47 | tolak 14:126 | ya 05:217 05:212 w/clinic_ops:424 | tolak 16:43 | tolak 17:123 |
| R cuti dokter | tolak 18:22 | tolak 05:227 | ya 05:221 w/clinic_ops:496 | ya* 05:225 w/doctor:601 | tolak 17:34 |
| U/D cuti langsung (selalu ditolak) | tolak 18:19 | tolak 14:93 18:27 | tolak 15:52 | tolak 16:41 | tolak 18:27 |
| C/U layanan dan tarif | tolak 18:19 | tolak 08:86 14:97 | ya 08:68 08:75 w/clinic_ops:516 w/clinic_ops:1033 i/clinic_ops:188 | tolak 16:59 16:60 | tolak 17:71 |
| R daftar tarif | tolak 18:60 | tolak 14:96 | ya 08:89 i/clinic_ops:188 | tolak 16:30 | tolak 17:33 |
| D layanan (selalu ditolak) | tolak 18:19 | tolak 14:98 | tolak 08:79 | tolak 18:27 | tolak 18:27 |

### Janji dan antrean

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C buat janji (book) | tolak 04:116 | ya 04:174 i/booking_race:132 w/booking:91 | tolak 04:216 | tolak 04:219 | tolak 04:222 |
| R janji (nama, telepon, status) | tolak 04:114 | ya* 04:275 w/visits:183 | ya* 04:292 w/clinic_ops:328 | ya* 04:308 w/doctor:164 | tolak 04:326 |
| Aksi batalkan oleh pasien | tolak 02:276 18:47 | ya 04:394 04:387 w/visits:142 | tolak 15:137 | tolak 16:96 | tolak 17:125 |
| U ubah jadwal (reschedule, 2x, 2 jam) | tolak 02:276 18:47 | ya 04:357 04:391 w/visits:156 | tolak 15:139 | tolak 16:98 | tolak 17:127 |
| Aksi batalkan oleh klinik | tolak 02:276 18:47 | tolak 14:120 | ya 05:189 05:187 w/clinic_ops:360 | tolak 16:71 | tolak 17:80 |
| Aksi tidak hadir | tolak 02:276 18:47 | tolak 14:122 | ya 05:178 w/clinic_ops:343 | tolak 16:73 | tolak 17:129 |
| Aksi check-in (kode booking/QR) | tolak 18:63 | tolak 05:74 | ya 05:58 05:53 w/clinic_ops:189 i/clinic_ops:127 | tolak 05:72 | tolak 17:78 |
| C pasien datang langsung | tolak 02:276 18:47 | tolak 14:118 | ya 05:66 05:167 w/clinic_ops:277 i/clinic_ops:148 | tolak 16:75 | tolak 17:82 |
| C kode pasien (10 menit) | tolak 18:61 | ya 05:141 w/account:23 | tolak 05:145 | tolak 16:94 | tolak 17:85 |
| Aksi panggil berikutnya / lewati | tolak 02:276 18:47 | tolak 14:114 14:116 | tolak 05:116 | ya 05:107 05:118 w/doctor:218 i/doctor_workspace:152 | tolak 17:84 |
| R antrean (hanya nomor) | tolak 05:102 | ya* 05:90 w/visits:33 i/patient_data:114 | ya 05:95 | ya* 05:100 | tolak 17:130 |
| C/U/D janji atau antrean langsung (selalu ditolak) | tolak 18:19 | tolak 04:208 04:210 14:67 | tolak 04:297 15:56 | tolak 16:51 16:52 | tolak 17:69 |

### Data kesehatan dan rekam medis

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R keluhan | tolak 04:331 | ya* 04:277 | tolak 07:65 | ya* 07:61 07:282 w/doctor:269 | tolak 07:68 |
| U keluhan (confirmed/checked_in) | tolak 18:19 | ya 04:281 14:58 | tolak 15:60 | tolak 16:54 | tolak 17:143 |
| C/D keluhan langsung (selalu ditolak) | tolak 18:19 | tolak 14:64 | tolak 15:58 | tolak 16:55 | tolak 18:27 |
| R profil kesehatan | tolak 04:332 | ya* 04:279 w/account:86 | tolak 07:66 | ya* 07:63 07:284 | tolak 07:69 |
| C/U profil kesehatan sendiri | tolak 18:58 | ya 04:261 14:44 w/account:71 i/patient_data:102 | tolak 15:146 | tolak 16:57 04:313 | tolak 17:75 |
| D profil kesehatan (selalu ditolak) | tolak 18:19 | tolak 14:49 | tolak 18:27 | tolak 18:27 | tolak 18:27 |
| C rekam medis (submit_record) | tolak 02:276 18:47 | tolak 07:85 | tolak 07:82 | ya 07:129 07:94 w/doctor:330 i/doctor_workspace:152 | tolak 07:88 |
| R rekam medis dan resep | tolak 07:179 | ya* 07:184 w/history:26 | tolak 07:191 | ya* 07:202 07:215 w/doctor:494 | tolak 07:218 |
| U/D rekam medis (selalu ditolak) | tolak 07:240 | tolak 07:231 | tolak 07:234 | tolak 07:226 07:227 w/doctor:536 | tolak 07:237 |
| C catatan tambahan (add_addendum) | tolak 02:276 18:47 | tolak 07:169 | tolak 07:172 | ya 07:156 07:166 w/doctor:548 | tolak 17:132 |
| R catatan tambahan | tolak 07:180 | ya* 07:186 | tolak 07:192 | ya* 07:204 | tolak 07:219 |
| U/D catatan tambahan (selalu ditolak) | tolak 07:37 | tolak 07:37 | tolak 07:37 | tolak 07:228 07:229 | tolak 07:37 |

### Tagihan dan laporan klinik

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| C tagihan (create_invoice) | tolak 02:276 18:47 | tolak 08:108 | ya 08:156 08:117 w/clinic_ops:551 i/full_flow:210 | tolak 08:105 | tolak 08:111 |
| R tagihan dan rincian | tolak 08:252 | ya* 08:273 w/history:64 | ya 08:263 w/clinic_ops:668 | tolak 08:255 | tolak 08:258 |
| Aksi bayar tagihan | tolak 02:276 18:47 | tolak 14:102 | ya 08:190 08:189 w/clinic_ops:641 | tolak 08:201 | tolak 17:133 |
| Aksi batalkan tagihan | tolak 02:276 18:47 | tolak 14:104 | ya 08:222 08:221 w/clinic_ops:654 | tolak 16:88 | tolak 17:147 |
| U/D tagihan langsung (selalu ditolak) | tolak 08:53 | tolak 14:100 | tolak 08:196 15:61 | tolak 08:53 | tolak 08:53 |
| R laporan per rentang (dan CSV) | tolak 11:128 | tolak 11:123 | ya 11:70 11:136 w/report:66 w/report:106 | tolak 11:121 | tolak 11:125 |

### Pemberitahuan

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R pemberitahuan sendiri | tolak 04:333 | ya 14:70 w/engagement:232 | tolak 15:140 | tolak 16:31 | tolak 04:329 |
| U tandai terbaca | tolak 18:19 | ya 04:455 14:74 w/engagement:255 i/direct_writes:99 | tolak 15:142 | tolak 16:134 | tolak 17:135 |
| C/D pemberitahuan langsung (selalu ditolak) | tolak 18:19 | tolak 04:42 14:75 | tolak 15:66 | tolak 18:27 16:135 | tolak 18:27 |

### Panel admin

| Operasi | Tamu | User | Klinik | Dokter | Admin |
|---|---|---|---|---|---|
| R ringkasan, antrean pemeriksaan, daftar klinik | tolak w/admin:480 | tolak w/admin:464 | tolak w/admin:470 | tolak 16:126 | ya w/admin:360 w/admin:389 w/admin:418 |
| Aksi putuskan klinik (4 centang + sumber telepon) | tolak 03:612 | tolak 03:149 | tolak 03:597 | tolak 16:128 | ya 03:257 03:205 w/admin:129 |
| Aksi putuskan dokter | tolak 02:276 18:47 | tolak 14:139 | tolak 03:601 | tolak 16:114 | ya 03:547 w/admin:311 |
| Aksi bekukan klinik | tolak 02:276 18:47 | tolak 14:141 | tolak 03:603 | tolak 16:112 | ya 03:286 w/admin:224 |
| Aksi aktifkan kembali | tolak 02:276 18:47 | tolak 14:171 | tolak 03:296 | tolak 03:606 | ya 03:302 w/admin:258 |
| C catatan admin | tolak 02:276 18:47 | tolak 03:609 | tolak 15:73 | tolak 16:110 | ya 03:624 17:38 w/admin:113 |
| R log tindakan | tolak 02:23 | tolak 01:121 | tolak 01:125 | tolak 16:132 | ya 01:131 w/admin:429 w/audit_labels:144 |
| C/U/D log langsung (selalu ditolak) | tolak 18:19 | tolak 18:27 | tolak 18:27 | tolak 18:27 | tolak 01:132 01:133 01:135 |
| R/C/U/D catatan pemeriksaan (clinic_checks) | tolak 18:22 | tolak 18:27 | tolak 15:50 | tolak 18:27 | ya* 17:30 17:60 |

## Fitur di sisi aplikasi (bukan CRUD per peran)

| Fitur | Tes |
|---|---|
| Masuk pasien lewat kode email, tanpa password | w/auth:96 i/auth:36 |
| Daftar dan masuk mitra, authenticator (TOTP) | w/auth:134 w/auth:151 i/auth:78 |
| Atur ulang password mitra | w/auth:286 i/auth:155 |
| Pembajakan akun lebih dulu (pre-hijack) | i/prehijack:28 i/prehijack:55 |
| Gerbang rute per peran (/admin, /dokter, mitra) | w/admin:459 w/doctor:644 `test/unit/admin_gate_test.dart`, `test/unit/doctor_gate_test.dart` |
| Pengingat lokal (hanya perangkat pasien) | w/engagement:277 w/engagement:294 `test/unit/reminders_test.dart`, `test/unit/reminder_sync_test.dart` |
| Unduh resep PDF tanpa diagnosis | w/history:50 w/doctor:590 `test/unit/prescription_pdf_test.dart` |
| Ekspor CSV laporan | w/report:106 `test/unit/csv_test.dart` |
| Dua pemesanan serentak pada slot yang sama | i/booking_race:132 i/booking_race:147 |
| Alur penuh lintas peran | i/full_flow:210 |
| Data contoh `seed.sql` (10/10/10/1) | 00:14 |

## Yang belum punya layar (bukan celah tes)

* Menyembunyikan entri direktori hanya lewat fungsi `hide_directory_clinic` (lihat `docs/PRIVACY.md`).
* Pasien mengubah keluhan dan pasien mengubah nama/HP: diizinkan database, belum ada layarnya.
* Cuti dokter tidak bisa diubah atau dihapus dari aplikasi (tidak ada hak maupun fungsi).
