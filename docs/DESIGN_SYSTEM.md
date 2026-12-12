# Design System: KlinikKu v3

Arah visual: **hijau hutan, putih, dan oranye.** Header hijau melengkung, grid spesialis berkartu putih dengan ikon oranye, banner
hijau gelap dengan tombol panah oranye, navigasi bawah berbentuk pil mengambang. Satu elemen tebal yang diingat: **tiket antrean**.
Gaya kartu "Soft UI": putih, radius 20, tanpa garis tepi, bayangan lembut berlapis. Tanpa gradien dan tanpa gambar unduhan.

Kode: `lib/core/theme.dart` (token), `lib/core/widgets.dart` + `lib/core/cards.dart` (komponen), `lib/core/ticket.dart` (tiket),
`lib/core/banner.dart` (banner + ilustrasi gambar sendiri), `lib/core/nav.dart` (navigasi pil).

## Warna

| Token | Terang | Gelap | Pakai untuk |
|---|---|---|---|
| `primary` forest | `#1F5C3A` | `#8FD3A8` | tombol utama, header, tiket, tautan, item aktif |
| `deep` | `#163F29` | `#163F29` | navigasi bawah, banner, bayangan |
| `primaryContainer` mint | `#E3EFE6` | `#25452F` | inisial klinik, pil status baik |
| `onPrimaryContainer` | `#163F29` | `#D5EBDC` | teks di atas mint |
| `tertiary` orange | `#E36A1B` | `#F4A36A` | ikon aksen, tombol panah (non-teks) |
| `secondary` orangeText | `#B4500C` | `#F4A36A` | oranye sebagai teks, ikon tile |
| `secondaryContainer` peach | `#FDEBDD` | `#3E2A1A` | lingkaran ikon tile, panel info |
| `surface` (latar) | `#F1F3F1` | `#0E1712` | latar layar |
| kartu | `#FFFFFF` | `#16231B` | kartu, kolom isian |
| `onSurface` ink | `#18221B` | `#E6EFE8` | teks utama |
| `onSurfaceVariant` muted | `#556157` | `#AEBBB1` | teks pendukung |
| `outline` field | `#6E7B71` | `#7E9086` | garis kolom isian |
| peringatan | `#A84A0A` / `#FDEBDD` | `#F4A36A` / `#3E2A1A` | status perhatian |
| bahaya | `#A3261C` / `#FBE3E0` | `#FFB4AB` / `#4A1E1A` | galat, dibatalkan, hapus akun |

Status selalu **ikon + teks**. Tidak ada hex mentah di layar: semua lewat `AppColors` / `ColorScheme`.

### Kontras (diukur dari nilai hex; teks >= 4,5:1, non-teks >= 3:1)

| Pasangan | Rasio |
|---|---|
| Terang: ink / putih, ink / latar | 16,36, 14,67 |
| muted / putih, latar, mint | 6,49, 5,82, 5,49 |
| putih / forest; putih 85% / forest (sapaan); putih / deep; putih 85% / deep (subjudul banner) | 7,92, 6,26, 11,82, 9,00 |
| krem `#CFE3D5` / forest (keterangan tiket) | 5,89 |
| forest / putih, mint, latar; onMint / mint | 7,92, 6,70, 7,11, 9,99 |
| orangeText `#B4500C` / putih, latar | 5,13, 4,60 |
| peringatan `#A84A0A` / peach; teks panel info `#6B2E05` / peach | 4,96, 8,97 |
| bahaya / `#FBE3E0`, putih | 6,02, 7,37 |
| ikon orange `#E36A1B` / putih (non-teks); putih / orange (panah); orange / deep | 3,31, 3,31, 3,57 |
| ikon tile orangeText / peach | 4,42 |
| ikon putih / deep (navigasi); ikon forest / putih (item aktif) | 11,82, 7,92 |
| garis isian `#6E7B71` / putih | 4,44 |
| Gelap: ink / latar, ink / kartu | 15,55, 13,85 |
| muted / kartu, latar | 8,17, 9,17 |
| primary / latar; onPrimary / primary | 10,48, 9,43 |
| primary / mintDark; `#D5EBDC` / mintDark | 6,11, 8,50 |
| oranye `#F4A36A` / peachDark; / kartu (ikon) | 6,64, 7,98 |
| `#FFE0CC` / peachDark (panel info); bahaya `#FFB4AB` / `#4A1E1A` | 10,82, 8,29 |
| garis isian `#7E9086` / kartu | 4,82 |

Catatan: oranye `#E36A1B` hanya untuk ikon dan bentuk, tidak pernah teks. Ikon spesialis di lingkaran peach memakai `#B4500C`
agar >= 4,4:1 (oranye terang hanya 2,85:1 di atas peach). Peringatan memakai `#A84A0A` (bukan `#B4500C`, yang hanya 4,42:1 di atas peach).

## Tipografi

Plus Jakarta Sans (SIL OFL, `assets/fonts/PlusJakartaSans/`, bobot 400 sampai 800), dibundel; tanpa `google_fonts`, tanpa unduhan.
Semua ukuran lewat `textTheme` sehingga mengikuti skala teks sistem (diuji sampai 2,0). Hanya angka hero tiket yang punya token sendiri
(`AppText.ticketHero`, 56/800). Kalimat biasa, tanpa huruf kapital semua.

| Gaya | Ukuran / bobot | Pakai untuk |
|---|---|---|
| headlineMedium | 32 / 800 / -0,5 | "Kota Medan" di header |
| headlineSmall | 24 / 800 | judul besar layar |
| titleLarge | 20 / 700 | judul bagian, judul banner |
| titleMedium | 18 / 700 | judul kartu (nama klinik, dokter) |
| titleSmall | 16 / 700 | label penting kecil |
| bodyLarge | 16 / 400, tinggi 1,55 | teks utama, deskripsi |
| bodyMedium | 15 / 400, tinggi 1,5 | meta kartu (kecamatan, jenis) |
| bodySmall | 13 / 400 | catatan, subjudul banner |
| labelLarge | 15 / 700 | tombol, label tile |
| labelMedium | 13 / 600 | pil status |
| labelSmall | 12 / 600 | terkecil; tidak ada teks di bawah 12 |

Jarak dalam kartu: judul ke meta 4, antar baris meta 6, padding kartu 16 (20 untuk kartu besar), antar kartu 12, tepi layar 20.

## Bentuk

Kartu dan tile 20, banner 24, header (sudut bawah) 28, tombol 14, kolom isian 14, kotak cari dan pil 999, tiket 24, tile inisial 16.
Target sentuh minimal 48dp (item navigasi 52dp, tombol panah banner 56dp).

## Kartu "Soft UI" (`AppCard`)

- Terang: putih, tanpa garis, dua lapis bayangan hijau tipis: `0 1 2 rgba(22,63,41,.05)` dan `0 8 24 rgba(22,63,41,.07)`.
- Gelap: tanpa bayangan; permukaan sedikit lebih terang dan garis 1px `outlineVariant`.
- Ditekan: skala 0,98 dan bayangan mengecil selama 120 ms; riak tetap terpotong mengikuti radius. Mati bila `MediaQuery.disableAnimations`.
- Fokus papan ketik: garis 3px primary.
- Kartu klinik, dokter, janji, riwayat memakai pola: tile inisial kiri, konten tengah, chevron muted kanan.

## Komponen

`AppCard`, `SectionHeader`, `StatusPill` (ikon + teks; good, warn, danger, info, neutral), `InfoPanel` (peach), `EmptyState`,
`ErrorState`, `IconText`, `InitialsTile` (mint, 56, radius 16), `LogoMark` (kotak forest dengan tanda tambah), `ToothIcon` (ikon gigi
digambar sendiri, garis 2/24 seperti ikon outlined), `SpecialtyTile` (ikon dalam lingkaran peach 44dp), `PromoBanner`,
`FloatingNavBar`, `QueueTicket`.

- **Header Beranda**: hijau forest, sudut bawah 28, selebar layar; isinya dibatasi `contentMaxWidth`.
- **Banner**: hijau deep, tinggi sekitar 185dp pada lebar 390; seluruhnya satu target ketuk (Semantics "Cari klinik"); ilustrasi
  (`CustomPainter`: bangunan, salib, daun) disembunyikan bila sempit atau teks besar.
- **Navigasi pil**: deep, margin 16, tinggi 68, radius 999; ikon garis putih; aktif = lingkaran putih 52dp berisi ikon forest. Tanpa label
  tampak, tetapi tiap item punya Semantics label (+ state terpilih) dan tooltip. Dipakai di shell pasien, klinik, dokter, admin; berlaku
  juga di layar lebar (dibatasi 480). Karena bar berada di slot `bottomNavigationBar`, isi tab berakhir tepat di atas pil.
- **Tiket antrean (elemen khas)**: forest, angka antrean atau jam sebagai pahlawan, perforasi dengan dua lekuk, kode booking + QR di kotak
  putih. Fade 220 ms saat muncul (dilewati bila `disableAnimations`).

## Boleh dan jangan

Boleh: satu elemen tebal per layar; ikon + teks untuk status; kartu putih tanpa garis; oranye untuk ikon dan tombol panah.
Jangan: oranye terang sebagai teks, status hanya dengan warna, tombol di bawah 48dp, hex mentah di layar, `fontSize` mentah di luar tema, emoji sebagai ikon.

## Tangkapan layar

`KLINIKKU_SCREENSHOTS=1 flutter test --tags screenshots --update-goldens test/screenshots` menulis `docs/screenshots/*.png`
(390x844 dp, rasio piksel 2; landscape 844x390; tablet 1024x1366). Bayangan lembut asli dinyalakan hanya di harness ini.
