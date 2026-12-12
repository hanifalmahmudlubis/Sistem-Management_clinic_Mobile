# Privasi KlinikKu

Dokumen ini menjelaskan data apa yang disimpan KlinikKu v3, siapa yang bisa membacanya, berapa lama disimpan, cara menghapus
akun, dan batas-batas yang jujur. Isinya sejalan dengan halaman Akun > Privasi di aplikasi.

## Data yang disimpan

| Data | Isi | Sumber |
|---|---|---|
| Profil | email login, nama lengkap, nomor telepon, waktu persetujuan | Anda, saat melengkapi profil |
| Profil kesehatan | tanggal lahir, jenis kelamin, alergi (opsional) | Anda |
| Janji | klinik, dokter, jam, status, nama dan telepon salinan saat memesan, keluhan | Anda dan klinik |
| Rekam medis | SOAP, resep, catatan untuk pasien, catatan tambahan | dokter penulis |
| Tagihan | nomor, rincian, total, status bayar, nama salinan | klinik |
| Ulasan | bintang, isi, nama disamarkan ("S*** A***"), balasan klinik | Anda dan klinik |
| Lainnya | favorit, pemberitahuan, laporan penyalahgunaan yang Anda kirim, kode pasien (hanya hash) | Anda dan sistem |

## Siapa membaca apa

| Data | Tamu | Pasien ybs. | Klinik ybs. | Dokter | Admin |
|---|---|---|---|---|---|
| Klinik dan dokter yang disetujui, slot terisi (tanpa nama) | baca | baca | baca/ubah | baca | baca |
| Nama, telepon, jam, status janji | tidak | baca | baca/ubah status | dokter pada janji itu, tanpa batas waktu | tidak |
| Keluhan, tanggal lahir, jenis kelamin, alergi | tidak | baca/ubah | tidak | dokter pada janji itu, sejak janji dibuat sampai 24 jam setelah selesai | tidak |
| Rekam medis dan resep | tidak | baca | tidak | hanya dokter penulisnya | tidak |
| Tagihan | tidak | baca | baca/ubah | tidak | tidak |
| Ulasan (nama disamarkan) | baca | tulis miliknya | balas | baca | sembunyikan |
| Data pendaftaran klinik dan dokter (izin, SIP) | tidak | tidak | miliknya | miliknya | baca dan putuskan |

Admin tidak membaca profil, janji, keluhan, atau rekam medis pasien, dan klinik tidak membaca keluhan dan rekam medis, **dengan
syarat dokter yang disetujui memang dokter yang dimaksud** (lihat butir 5 di "Batas yang jujur"). Dokter lain di klinik yang sama tidak
membaca rekam medis yang bukan ditulisnya. Janji yang dibatalkan langsung menutup akses dokter ke data kesehatan. Hanya data
kesehatan dan keluhan yang dibatasi jendela 24 jam; **nama dan telepon pada janji tetap terbaca dokter tanpa batas waktu**.

## Penyimpanan

* Rekam medis yang sudah dikirim tidak bisa diubah atau dihapus. Koreksi ditulis sebagai catatan tambahan oleh penulisnya.
* Rekam medis disimpan terus pada dokter penulisnya, dengan nama pasien saat kunjungan, juga setelah akun pasien dihapus.
* Tagihan disimpan di klinik sebagai catatan pembayaran.
* Kode pasien berlaku 10 menit dan hanya hash-nya yang disimpan.
* Pengingat janji dijadwalkan di perangkat Anda, bukan di server, dan memuat nama dokter serta jam saja. Di Android, isinya
  disembunyikan di layar kunci (visibilitas pribadi).

## Menghapus akun pasien

Akun > Hapus akun, ketik `HAPUS`, lalu konfirmasi. Dalam satu transaksi di database:

1. Janji mendatang dibatalkan dengan alasan "Akun pasien dihapus"; slot kembali kosong dan antrean diperbarui.
2. Nama dan telepon pada semua janji dan tagihan Anda diganti menjadi "Akun dihapus" dan kosong; keluhan dikosongkan; tautan ke akun diputus.
3. Ulasan Anda dihapus dan rating klinik terkait dihitung ulang.
4. Profil, profil kesehatan, favorit, pemberitahuan, kode pasien, laporan yang Anda kirim, dan baris akun login dihapus (lihat "Yang tidak ikut terhapus" di bawah: jejak login platform tetap ada).
5. Rekam medis dan catatan tambahannya tetap pada dokter penulis dengan nama Anda saat kunjungan. Setelah itu Anda sendiri tidak bisa lagi membukanya.
6. Satu baris log "Akun pasien dihapus" ditulis tanpa pelaku dan tanpa id akun.

Aplikasi lalu membersihkan pilihan janji dan pengingat di perangkat dan keluar. Mendaftar lagi dengan email yang sama membuat
akun baru tanpa akses ke data lama. Sesi lama yang masih beredar tidak membaca apa pun karena akunnya tidak ada lagi.

Akun mitra (klinik, dokter, admin) tidak bisa dihapus dari aplikasi karena terkait data klinik dan rekam medis; hubungi admin.
Penghapusan juga ditolak (`account_in_use`) untuk akun yang memiliki pengajuan klinik, terhubung sebagai dokter, atau pernah menulis rekam medis atau catatan tambahan.

## Yang tidak ikut terhapus

* **Jejak login platform.** Tabel `auth.audit_log_entries` (email dan alamat IP saat masuk) serta log dan cadangan platform Supabase
  dapat menyimpan jejak login setelah akun dihapus. Hanya pemilik proyek yang bisa mengaksesnya.
* **Kunjungan langsung tanpa kode pasien.** Klinik yang mencatat kunjungan datang-langsung tanpa kode pasien menyimpan nama
  dan telepon yang diketik petugas; itu bukan data akun Anda dan tidak dianonimkan.
* **Teks bebas klinik.** Isian klinik seperti alasan pembatalan janji (`cancel_reason`), alasan pembatalan tagihan (`void_reason`),
  dan nama baris rincian tagihan tidak dibersihkan; klinik diminta tidak menulis data pribadi di sana.
* **Catatan admin.** Catatan admin tentang akun (`add_admin_note`, target `user`) menyimpan id lama akun di `audit_logs` yang
  hanya bisa ditambah, tidak bisa dihapus. Id itu tidak lagi menunjuk ke akun mana pun.
* **Rekam medis** tetap pada dokter penulis (lihat Penyimpanan).

## Batas yang jujur

1. **Pemilik proyek bisa membuka database.** Pemegang akun Supabase proyek ini secara teknis dapat membuka seluruh isi
   database, termasuk rekam medis. Enkripsi ujung ke ujung tidak dibuat di v3. Hak akses di atas dijaga aplikasi dan aturan
   database, bukan kriptografi terhadap pemilik proyek.
2. **Tautan kunjungan langsung.** Petugas klinik hanya membaca rekam medis bila kunjungan langsung ditautkan ke akun yang
   mereka kendalikan lewat kode pasien. Kode itu hanya Anda yang menampilkan, berlaku 10 menit, dan sekali pakai.
3. **Nama pengulas.** Nama disamarkan, tetapi klinik bisa mempersempit ulasan ke pasien yang datang pada hari yang sama.
4. **Direktori klinik.** Entri "Belum bergabung" berasal dari OpenStreetMap (data © kontributor OpenStreetMap, lisensi ODbL,
   https://www.openstreetmap.org/copyright) dan memuat nama praktik profesional yang sudah publik. Lihat bagian berikut untuk
   permintaan penghapusan.

5. **Email dokter dipilih klinik.** `add_doctor` dan `update_doctor` menerima email dokter dari klinik; `accept_doctor_invite`
   hanya mencocokkan email itu, dan `decide_doctor` (admin) memeriksa nama dan SIP saja. Klinik yang mengundang nama dan SIP dokter
   sungguhan dengan email yang ia kendalikan, lalu disetujui, dapat membaca keluhan, data kesehatan, dan rekam medis pasien dokter
   itu. Pencegahnya adalah langkah manusia: admin menelepon dokter (nomor dari sumber resmi, bukan dari klinik) dan mengonfirmasi
   email yang akan disetujui. Layar pemeriksaan dokter mewajibkan centang "Saya sudah menelepon dokter dan mengonfirmasi email
   dokter" sebelum tombol Setujui aktif. Ini **penjaga di layar saja**; database tidak memaksakannya, jadi admin yang memanggil
   fungsi langsung tidak terhalang.
6. **Event realtime DELETE** hanya membawa kunci utama baris (bukan isinya); isi baris tetap dijaga RLS.
7. **RPC tamu tanpa batas laju.** `available_slots` dan `search_clinics` bisa dipanggil tamu tanpa batas laju. Risiko ini diterima
   di paket gratis (data yang dikembalikan sudah publik).
8. **Sesi mitra tidak dibatasi waktu.** Paket gratis tidak punya batas umur sesi/refresh token. HP klinik yang hilang tetap punya
   akses sampai password diatur ulang (itu mengeluarkan semua sesi). Lihat `docs/SETUP.md`, daftar go-live.
9. **Email di URL web.** Pada build web, layar kode memuat email di URL (`/masuk/kode?email=...`) agar layar tetap hidup saat
   dimuat ulang. Email itu bisa tersimpan di riwayat peramban; jangan masuk dari komputer bersama tanpa membersihkan riwayat.

## Permintaan menghapus entri direktori

Pemilik praktik yang ingin entrinya tidak tampil menghubungi admin. Admin menyembunyikan entri lewat fungsi database
`hide_directory_clinic(id, alasan)` (hanya admin dengan sesi kuat: password dan authenticator; alasan minimal 5 karakter;
tercatat di log sebagai "Entri direktori disembunyikan"). Aplikasi v3 belum punya tombol untuk ini; pemilik proyek memanggilnya
lewat REST dengan sesi admin, atau, dari SQL Editor Supabase (berjalan sebagai pemilik database, tanpa sesi aplikasi):

```sql
begin;
update public.directory_clinics set hidden_at = now() where id = '<id entri direktori>';
insert into public.audit_logs (actor_id, action, target, target_id, reason)
values (null, 'directory_hidden', 'directory', '<id entri direktori>', 'Permintaan pemilik praktik');
commit;
```

Kedua pernyataan harus dijalankan bersama agar tindakan tercatat di log (label "Entri direktori disembunyikan").

Entri tersembunyi tidak lagi terbaca tamu maupun pengguna; admin tetap melihatnya. Data OpenStreetMap sumbernya tidak
berubah; koreksi di sumber dilakukan di OpenStreetMap.
