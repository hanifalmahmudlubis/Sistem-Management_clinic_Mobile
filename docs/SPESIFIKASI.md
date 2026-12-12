# Desain KlinikKu v3: janji temu klinik di Kota Medan

Status: menunggu persetujuan pemilik proyek. Tanggal: 10 Desember 2026. Branch: `development`.

Tanda **[U]** = permintaan pemilik proyek. Tanda **[S]** = usulan perancang yang ikut disetujui atau dikoreksi lewat dokumen ini.

## 1. Tujuan

KlinikKu v2 adalah aplikasi internal satu klinik: pasien harus punya kode klinik dan login sebelum melihat apa pun.
v3 membaliknya menjadi aplikasi untuk **masyarakat** [U], mirip alur janji temu di Halodoc dan antrean di Mobile JKN:
cari klinik, lihat dokter dan jadwal, buat janji, pantau antrean, terima hasil pemeriksaan.

Proyek ini adalah peningkatan total aplikasi mobile manajemen klinik yang sudah ada [U].

**Berhasil jika**
1. Orang tanpa akun bisa melihat klinik, dokter, dan slot kosong.
2. User baru bisa dari "Buat janji" sampai janji tersimpan tanpa membuat password.
3. Klinik yang belum disetujui admin tidak pernah tampil sebagai klinik terverifikasi dan tidak bisa menerima janji.
4. Rekam medis hanya terbaca oleh dokter penulisnya dan pasiennya, dibuktikan dengan tes di database.
5. Semua berjalan tanpa biaya bulanan.

**Dianggap gagal jika** klinik palsu bisa menerima pasien, petugas klinik atau admin bisa membaca rekam medis lewat
aplikasi, atau dua orang mendapat slot yang sama.

## 2. Di luar cakupan

Tidak dibuat [U]: booking untuk anggota keluarga, chat dokter, pembayaran online, integrasi BPJS, unggah dokumen izin.
Tidak dibuat [S]: klinik di luar Kota Medan, klinik multi-cabang, push notification dari server, pemindahan data Firebase v2
(diasumsikan belum ada data klinik sungguhan), tema warna per klinik, kode gabung klinik,
akun petugas terpisah. Satu klinik memakai satu akun; peran pemilik, admin klinik, dan resepsionis v2 dilebur ke akun itu.

## 3. Pendekatan teknologi

| Pilihan | Untung | Rugi |
|---|---|---|
| **Flutter + Supabase (PostgreSQL)**, dipilih [S] | Akses per baris (RLS), pencarian dan laporan dengan SQL, bisa diuji lokal dengan Docker | Lapisan data ditulis ulang |
| Flutter + Firebase (v2) | Perubahan paling sedikit | Pencarian dan laporan terbatas, Cloud Functions perlu Blaze |
| Flutter + Laravel + MySQL | Kendali penuh | Server, keamanan, dan realtime diurus sendiri |

Pemilik proyek meminta saran database yang mudah dan gratis, lalu menanggapi usulan ini hanya dengan koreksi fitur.
Persetujuan atas dokumen ini sekaligus menyetujui Supabase.

Batas paket gratis menurut halaman resmi Supabase: database 500 MB, file 1 GB, 50.000 user aktif/bulan, 200 koneksi
realtime serentak. Proyek **dijeda setelah 1 minggu tanpa aktivitas** dan **tidak ada backup otomatis**. Pengirim email
bawaan hanya mengirim ke anggota tim (2 email/jam), jadi email ke pengguna umum wajib memakai SMTP sendiri yang gratis.

## 4. Sumber data klinik

| Sumber | Temuan | Keputusan |
|---|---|---|
| SATUSEHAT Master Sarana Index (Kemenkes) | Resmi; filter `kode_kabkota` dan `jenis_sarana=103` (klinik); berisi alamat, telepon, koordinat | Tidak dipakai. Kredensial perlu persetujuan Kemenkes, dan akses produksi untuk fasyankes atau mitra terverifikasi |
| Satu Data Medan | Tidak ditemukan daftar alamat klinik | Tidak dipakai |
| OpenStreetMap (Overpass) | Gratis tanpa akun. Uji 10 Desember 2026 pada kotak wilayah Medan: 109 `clinic`, 102 bernama, hanya 6 beralamat jalan dan 1 bertelepon; sebagian puskesmas atau di luar kota | Hanya sebagai daftar awal |

Tidak ada API terbuka yang cukup lengkap. Sesuai arahan pemilik proyek, cakupan dipersempit ke **Kota Medan dan klinik
mendaftar sendiri** [U].

Agar aplikasi tidak kosong saat baru dibuka [S]: nama dan koordinat klinik dari OpenStreetMap diimpor **satu kali** lewat
skrip ke tabel direktori, setelah membuang puskesmas, entri tanpa nama, dan titik di luar batas Kota Medan. Entri ini
berlabel "Belum bergabung", tanpa dokter, tanpa tombol janji. Tombolnya "Ini klinik saya? Daftarkan", yang membuka
pendaftaran biasa dengan nama terisi; pemeriksaannya sama. Saat pendaftaran itu disetujui, entri direktori disembunyikan.
Aplikasi menampilkan atribusi "© kontributor OpenStreetMap" (lisensi ODbL).

## 5. Peran dan akses

Satu akun punya satu peran. Peran disimpan di database dan tidak bisa diubah dari aplikasi oleh pemilik akun.

| Peran | Cara mendapat | Fungsi |
|---|---|---|
| Tamu | Tanpa login | Lihat dan cari klinik, dokter, slot kosong, ulasan |
| **User** [U] | Login pertama | Buat janji, antrean, hasil periksa, tagihan, favorit, ulasan |
| **Klinik** [U] | "Daftarkan klinik", lalu disetujui admin | Profil, dokter, jadwal, antrean, tagihan, laporan |
| Dokter (sub-akun klinik) [S] | Undangan klinik | Antrean miliknya, rekam medis yang ia tulis |
| **Admin** [U] | Skrip SQL oleh pemilik proyek | Verifikasi, pembekuan, laporan pengguna, log |

Di v3 admin adalah pemilik proyek sendiri [S]. Bila kelak ada admin lain, ia hanya mendapat akun aplikasi, bukan akses dashboard Supabase.

Dokter perlu akun sendiri karena rekam medis hanya boleh dilihat dokter yang mengirim dan pasiennya [U]. Dokter yang
praktik di dua klinik memakai dua akun dengan email berbeda.

### Matriks data

| Data | Tamu | Pasien ybs. | Klinik ybs. | Dokter ybs. | Admin |
|---|---|---|---|---|---|
| Klinik dan dokter disetujui, slot terisi (tanpa nama) | baca | baca | baca/ubah | baca | baca |
| Data izin klinik dan SIP | – | – | baca/ubah | miliknya | baca/putuskan |
| Nama, telepon, jadwal, status janji | – | baca | baca/ubah status | baca/ubah status | – |
| Keluhan, tanggal lahir, jenis kelamin, alergi | – | baca/ubah | – | baca, untuk pasien pada janjinya | – |
| Rekam medis dan resep | – | baca | – | tulis dan baca miliknya | – |
| Tagihan | – | baca | baca/ubah | – | – |
| Ulasan | baca | tulis miliknya | balas | baca | sembunyikan |

- "Dokter ybs." untuk rekam medis berarti **hanya penulisnya**. Dokter lain di klinik yang sama tidak bisa membaca.
- Pasien bisa menunjukkan rekam medis dari HP-nya sendiri bila berobat ke dokter lain. Tidak ada fitur berbagi akses.
- Dokter membaca data kesehatan pasien sejak janji dibuat sampai 24 jam setelah selesai. Setelah itu hanya rekam medis
  yang ia tulis. Janji batal langsung menutup akses.
- Rekam medis yang dikirim tidak bisa diubah atau dihapus. Koreksi ditulis sebagai catatan tambahan oleh penulisnya.
- Dokter yang dinonaktifkan atau kliniknya dibekukan tidak bisa menulis rekam medis baru, tapi masih bisa membaca miliknya.
- Batasan jujur: pemegang akun Supabase pemilik proyek secara teknis bisa membuka database. Ini ditulis di README dan
  kebijakan privasi. Enkripsi ujung ke ujung tidak dibuat di v3.

## 6. Login

**User, dibuat mudah** [U]: tombol "Lanjut dengan Google", atau isi email lalu masukkan kode 6 angka. Tanpa password.
Setelah login pertama hanya diminta nama dan nomor HP, ditambah persetujuan pemrosesan data kesehatan. Aplikasi kembali ke
janji yang sedang dibuat dengan pilihan dokter, tanggal, dan jam masih utuh. Tanggal lahir, jenis kelamin, dan alergi opsional.

**Klinik, dibuat ketat** [U]: email dan password minimal 12 karakter, verifikasi email, lalu wajib kode authenticator
(Google Authenticator atau sejenis) pada setiap login baru. Dokter dan admin memakai aturan yang sama [S]. Database menolak
akses data klinik, dokter, dan admin bila sesi belum melewati langkah kedua, bukan hanya layarnya yang terkunci.
Kehilangan HP: pemilik proyek mereset authenticator klinik, dokter, atau admin setelah menelepon nomor klinik yang terverifikasi. Reset
dilakukan lewat dashboard Supabase, bukan lewat aplikasi, lalu dicatat sebagai catatan manual di log tindakan.

**Undangan dokter** [S]: klinik mengisi nama, spesialisasi, email, dan SIP. Aplikasi memberi kode undangan sekali pakai
(berlaku 7 hari) yang dibagikan klinik sendiri. Dokter mendaftar lewat "Saya dokter" dengan kode itu, dan email terverifikasinya
harus sama dengan email undangan.

## 7. Verifikasi klinik

Data wajib, tanpa unggah file [U]: nama dan jenis klinik (pratama/utama), nomor izin klinik dan masa berlakunya, NIB (13 angka),
nama, SIP, dan masa berlaku SIP dokter penanggung jawab, alamat, kecamatan (21 kecamatan Medan), titik koordinat opsional,
telepon kantor, nama dan HP penanggung jawab akun, pernyataan bahwa data benar.

```
draf → diajukan → disetujui ⇄ dibekukan
          ↓  ↑
   perlu perbaikan        diajukan → ditolak (akhir)
```

- Pengajuan baru bisa dikirim setelah email terverifikasi dan authenticator aktif.
- Nomor izin dan NIB tidak boleh dipakai dua klinik yang sedang diajukan, disetujui, atau dibekukan.
- Admin wajib mencentang: izin cocok, NIB cocok di OSS, SIP penanggung jawab cocok, dan sudah menelepon klinik lewat nomor dari
  **sumber lain** (bukan nomor dari formulir). Tanpa keempatnya, tombol Setujui mati dan database juga menolak.
- "Perlu perbaikan", "ditolak", dan "dibekukan" wajib beralasan; klinik melihat alasannya.
- Setelah disetujui, mengubah nama, alamat, nomor izin, NIB, atau penanggung jawab dikirim sebagai **usulan perubahan**.
  Data lama tetap tampil sampai admin menyetujui. Jam buka, deskripsi, dan layanan bebas diubah.
- Izin kedaluwarsa: klinik otomatis tidak bisa menerima janji baru. Klinik diingatkan di dashboard mulai 30 hari sebelumnya.
- Setiap dokter juga diperiksa admin (nama dan SIP) sebelum tampil dan bisa dipesan.
- Membekukan klinik menyembunyikannya dan **membatalkan janji mendatang** dengan alasan "Klinik sedang tidak melayani".
- Klinik yang dibekukan langsung kehilangan akses ke nama, telepon, dan janji pasien. Ia hanya bisa melihat status, alasan pembekuan, profilnya,
  dan angka laporan tanpa nama [S]. Aktif kembali tidak menghidupkan janji yang sudah dibatalkan.

Tidak ada sistem yang menjamin nol klinik palsu. Pertahanannya adalah gabungan pemeriksaan di atas, laporan pengguna, dan pembekuan cepat.

## 8. Janji temu dan antrean

```
terkonfirmasi → check-in (nomor antrean) → diperiksa → selesai
      ↓                     ↓
 dibatalkan / tidak hadir   dibatalkan
```

- Janji langsung terkonfirmasi karena slot berasal dari jadwal klinik [S]. Status "menunggu" dari v2 dihapus.
- Jadwal mingguan per dokter, boleh lebih dari satu sesi per hari, durasi slot per dokter (default 30 menit). Booking sampai 30
  hari ke depan. Semua waktu memakai WIB dan jam server.
- Anti double-booking dijamin batasan unik di database untuk dokter dan waktu mulai pada janji aktif.
- Batas per user [S]: 3 janji mendatang, dan 1 janji per klinik per hari. Ini mencegah slot dihabiskan satu orang.
- User bisa membatalkan atau **mengubah jadwal** sampai 2 jam sebelum mulai, maksimal 2 kali ubah per janji, pada dokter yang sama.
  Slot lama dilepas dan slot baru dikunci dalam satu langkah.
- **Cuti dokter**: rentang tanggal. Bila ada janji pada rentang itu, klinik melihat daftarnya dan harus mengonfirmasi; janji
  dibatalkan dengan alasan "Dokter cuti". Perubahan jadwal mingguan tidak membatalkan janji yang sudah ada.
- **Check-in**: setiap janji punya kode booking 6 karakter dan QR. Petugas klinik memindai atau mengetik kodenya pada hari janji, lalu
  nomor antrean keluar per dokter per hari.
- **Antrean langsung**: pasien melihat nomornya, nomor yang sedang diperiksa, dan sisa di depannya, berubah tanpa muat ulang.
  Data antrean tidak memuat nama pasien lain. Dokter memanggil berikutnya sesuai nomor, dan bisa melewati yang tidak ada di tempat.
- **Pasien datang langsung** tetap dilayani [S]: klinik memasukkan nama dan telepon, lalu pasien masuk antrean tanpa mengambil slot.
  Pasien yang punya akun menunjukkan **kode pasien** (QR sekali pakai, berlaku 10 menit) dari menu Akun untuk dipindai petugas. Hanya cara ini yang
  menautkan kunjungan ke akunnya; nama atau nomor telepon yang sama tidak pernah menautkan otomatis, supaya rekam medis tidak masuk ke akun orang lain.
  Tanpa kode, rekam medis hanya bisa dibaca dokter penulis dan tidak ditautkan belakangan.
- "Tidak hadir" bisa ditandai petugas mulai 30 menit setelah jam janji. Dokter menyelesaikan kunjungan dengan mengirim rekam medis.

**Pengingat** [U]: notifikasi lokal di HP, H-1 pukul 18.00 dan 2 jam sebelum janji, disesuaikan bila jadwal berubah atau batal.
Pembatalan oleh klinik muncul di kotak **Pemberitahuan** di aplikasi dan langsung terlihat bila aplikasi terbuka. Tanpa server push,
HP yang aplikasinya tertutup tidak menerima kabar seketika, jadi klinik juga mendapat tombol telepon/WhatsApp pasien pada daftar
janji yang dibatalkan. Bila penyebabnya pembekuan oleh admin, tombol itu tidak ada dan pasien baru tahu saat membuka aplikasi; celah ini diterima di v3.
Teks pengingat selalu meminta pasien mengecek status di aplikasi sebelum berangkat.

## 9. Rekam medis dan tagihan

- Rekam medis memakai SOAP: keluhan, pemeriksaan, diagnosis (wajib), rencana, resep per baris, catatan untuk pasien.
- Pasien menerimanya di menu Riwayat segera setelah dokter mengirim.
- Dokter penulis dan pasien bisa mencetak atau menyimpan resep sebagai PDF [S]. Ini jalur resep ke apotek, juga untuk pasien tanpa akun, tanpa
  membuka rekam medis kepada petugas klinik.
- Tagihan hanya **catatan pembayaran di klinik**: tunai, transfer, QRIS milik klinik, atau debit. Isinya tarif dokter dan
  layanan dari daftar tarif. Total dihitung di database, dan tagihan lunas tidak bisa diubah. Salah catat dibatalkan dengan alasan.
- Klinik melihat nama layanan di tagihan, tapi tidak melihat diagnosis atau resep.

## 10. Fitur per peran

**User dan tamu.** Cari nama klinik, dokter, atau spesialis; filter kecamatan, spesialis, dan buka hari ini; urut nama atau rating.
Pencarian berdasarkan kota diganti kecamatan karena cakupannya hanya Medan. Detail klinik berisi lencana terverifikasi, jam buka, alamat,
tombol telepon dan peta (membuka aplikasi peta), dokter, dan ulasan. Favorit klinik. Ulasan 1–5 bintang dan teks, satu per janji selesai,
sampai 30 hari sesudahnya. Lapor klinik atau ulasan. Hapus akun: profil dan data kontak dianonimkan, janji mendatang dibatalkan,
sedangkan rekam medis tetap ada pada dokter penulis dengan nama pasien saat kunjungan.

**Klinik.** Status verifikasi dan alasannya, antrean hari ini, check-in, kalender janji, dokter, jadwal, cuti, layanan dan tarif, tagihan,
balas ulasan. Laporan per rentang tanggal: jumlah janji, selesai, batal, tidak hadir, pendapatan lunas, dan rincian per dokter, dengan ekspor CSV.

**Dokter.** Antrean hari ini, panggil dan lewati, data pasien pada janji, tulis rekam medis, arsip tulisannya. Jadwal hanya baca.

**Admin.** Antrean pemeriksaan klinik, dokter, dan usulan perubahan; daftar klinik dengan bekukan/aktifkan; laporan pengguna (tindak atau tutup);
sembunyikan ulasan; ringkasan jumlah; log tindakan. Log mencatat siapa, apa, kapan, dan alasannya, ditulis oleh database dan tidak bisa diubah atau
dihapus dari aplikasi.

## 11. Tampilan

Satu aplikasi untuk semua peran; navigasi menyesuaikan peran. Android menjadi sasaran utama, dan build web dipakai klinik serta admin di komputer [S].
Kode iOS tidak dihapus, tapi tidak diuji. Runner Linux, macOS, dan Windows dihapus.

```
┌──────────────────────────┐   ┌──────────────────────────┐
│ Mau berobat ke mana?     │   │ Antrean Anda             │
│ [ Cari klinik, dokter  ] │   │                          │
│ Umum  Gigi  Anak  Mata > │   │            12            │
│                          │   │ Sedang diperiksa: 9      │
│ Janji berikutnya         │   │ 2 orang lagi sebelum Anda│
│ (hanya bila sudah login) │   │                          │
│                          │   │ dr. … · 10.00            │
│ Klinik di Medan          │   │ [QR]  KODE K7M2QX        │
│ Nama · Terverifikasi     │   │                          │
│ Medan Baru · 4,8 · Buka  │   │ Ubah jadwal   Batalkan   │
│                          │   │                          │
│ Beranda Janji Riwayat Akun│  │                          │
└──────────────────────────┘   └──────────────────────────┘
```

Tab Janji, Riwayat, dan Akun tetap terlihat oleh tamu, berisi ajakan masuk. Bahasa Indonesia, target sentuh minimal 48 dp, kontras teks 4.5:1,
status tidak hanya dibedakan warna, dan setiap daftar punya keadaan memuat, kosong, dan gagal. Arah visual baru ditentukan pelaksana dengan skill
`frontend-design`, tanpa meniru logo, warna, atau aset Halodoc maupun Mobile JKN.

## 12. Batasan teknis

- Pertahankan Flutter, Dart, `provider`, dan `intl`. Logika slot, status, dan tagihan v2 dipakai ulang bila masih cocok. Semua paket Firebase dihapus.
- Semua aturan akses ada di database (RLS pada setiap tabel, default tolak). Perubahan status, booking, dan persetujuan lewat fungsi database,
  bukan ubah tabel langsung.
- RLS bekerja per baris, jadi data dengan pembaca berbeda disimpan di tabel berbeda. Keluhan tidak boleh satu tabel dengan janji.
- Aplikasi hanya membawa URL dan kunci publik Supabase lewat berkas konfigurasi yang tidak di-commit. Kunci `service_role` tidak pernah ada di aplikasi atau repo.
- Skema disimpan sebagai berkas migrasi, dan seluruh sistem bisa dijalankan lokal dengan Docker berisi data contoh yang jelas fiktif.
- Riwayat git lama berisi konfigurasi Firebase v2. Pemilik proyek menonaktifkan proyek Firebase itu setelah v3 dipakai.

## 13. Pengujian dan penyelesaian

- Tes database untuk setiap sel matriks §5, termasuk percobaan yang harus ditolak: klinik, admin, dan dokter lain membaca rekam medis; sesi klinik tanpa
  authenticator; user mengubah perannya sendiri; booking ke klinik belum disetujui.
- Tes dua booking serentak pada slot yang sama: tepat satu berhasil.
- Unit test logika dan tes alur aplikasi: tamu → login → booking → check-in → periksa → rekam medis → tagihan → ulasan.
- `flutter analyze` bersih, build APK dan web berhasil, lalu pemindaian keamanan otomatis.
- README, PRD, arsitektur, design system, dan panduan setup ditulis ulang untuk v3. Dokumen v2 yang tidak berlaku dihapus.
- Branch `development` di-push ke `origin` (GitHub, satu-satunya remote), tanpa menggabungkannya ke `main`. Bila pemilik proyek memberi URL GitLab, branch di-push ke sana.

Pengerjaan dibagi empat tahap yang masing-masing bisa dijalankan: (1) database, akses, login, dan jelajah tamu; (2) pendaftaran klinik, dokter, dan
admin; (3) janji, antrean, rekam medis, dan tagihan; (4) pengingat, ulasan, laporan, dan dokumentasi.

**Yang harus disiapkan pemilik proyek** (semuanya di akhir; pengembangan berjalan lokal tanpa ini): akun dan proyek Supabase, OAuth client Google,
SMTP gratis, dan akun admin pertama. Langkahnya ditulis di panduan setup. Panduan itu juga memuat cara backup manual terenkripsi ke komputer sendiri
dan cara mengaktifkan kembali proyek yang dijeda.

## 14. Diserahkan kepada pelaksana

Nama tabel dan fungsi, struktur folder, pustaka navigasi, pemindai QR, notifikasi, tata letak rinci, data contoh, daftar spesialisasi awal, batas panjang teks,
dan pesan galat.
