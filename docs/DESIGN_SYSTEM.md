# Design System — KlinikKu v3

Arah visual: **tenang, tegas, mudah dibaca.** Aplikasi untuk warga Medan yang mencari klinik: bukan merah-putih
aplikasi kesehatan populer, bukan hijau BPJS. Satu warna tinta biru tua sebagai tulang punggung, kunyit tua sebagai
penanda kedua, kartu bergaris tipis tanpa bayangan. Satu hal yang diingat: **judul besar tebal dengan jarak huruf rapat**
di atas kertas dingin kebiruan. Tidak ada gradien, ilustrasi, atau dekorasi.

Kode: `lib/core/theme.dart` (token), `lib/core/widgets.dart` (komponen bersama).

## Warna

| Token | Terang | Gelap | Pakai untuk |
|---|---|---|---|
| `primary` (ink) | `#1B2559` | `#B5BEFF` | tombol utama, item terpilih, tautan |
| `primaryContainer` | `#E6E9F7` | `#2A3166` | latar item terpilih, status netral |
| `secondary` (saffron) | `#8A5200` | `#F2B866` | bintang rating, peringatan |
| `secondaryContainer` | `#FBEBD0` | `#4A3410` | latar status peringatan |
| `surface` (paper) | `#F7F8FB` | `#11142A` | latar layar |
| `surfaceContainerHighest` | `#FFFFFF` | `#1A1E38` | kartu, kolom isian, bilah navigasi |
| `onSurface` | `#151A30` | `#EEF0FA` | teks utama |
| `onSurfaceVariant` | `#4A5170` | `#B4BAD6` | teks pendukung |
| `outline` / `outlineVariant` | `#6B7396` / `#C9CEDD` | `#7C84AD` / `#3A4066` | batas kolom isian / batas kartu |
| `tertiary` (ok) | `#14663A` | `#7BD79D` | status baik (buka, selesai) |
| `error` | `#A8231B` | `#FFB4AB` | galat |

Kontras teks terhadap latarnya minimal 4,5:1 (teks utama sekitar 15:1, teks pendukung sekitar 7:1, saffron di atas
putih sekitar 6:1). Mode gelap memakai pasangan yang sudah ditentukan di atas, bukan hasil pembalikan otomatis.

### Status = ikon + teks + warna

Komponen `StatusLabel` selalu memuat ikon dan teks; warna hanya penguat. Contoh: "Buka hari ini" (ikon centang,
hijau), "Tutup hari ini" (ikon minus, netral), "Belum bergabung" (ikon info, netral).

## Huruf

Hanya font sistem (tanpa unduhan, tanpa `google_fonts`). Kepribadian datang dari bobot dan jarak huruf.

| Peran | Gaya | Pakai untuk |
|---|---|---|
| `headlineMedium` | w800, -0,5 spasi huruf, tinggi baris 1,15 | judul beranda |
| `headlineSmall` | w800, -0,3 | nama klinik di halaman detail |
| `titleLarge` | w700 | judul bagian dan app bar |
| `titleMedium` | w700 | nama di kartu |
| `bodyLarge` / `bodyMedium` | normal, tinggi baris 1,45 | isi teks |
| `labelLarge` | w700 | tombol |

Panjang baris isi dibatasi `contentMaxWidth` = 720dp. Teks tidak pernah huruf kapital semua.

## Jarak dan bentuk

- Jarak (`Gap`): 4, 8, 12, 16, 24, 32. Padding layar 16.
- Kartu: radius 14, garis 1dp `outlineVariant`, tanpa bayangan. Tombol dan kolom isian: radius 10. Status: pil penuh.
- Area sentuh minimal 48dp (tombol, tautan, chip, tab). Navigasi bawah 68dp; layar lebar (>= 720dp) memakai
  `NavigationRail`.
- Layar harus tahan lebar 360 dan 1280, skala teks 2,0, mode terang dan gelap tanpa overflow (diuji di
  `test/widget/browse_test.dart`).

## Komponen bersama (`lib/core/widgets.dart`)

- `AsyncView<T>`: memuat, kosong, gagal dengan tombol "Coba lagi". Wajib untuk setiap daftar.
- `MessageView`: ikon, judul, penjelasan, satu aksi. Dipakai untuk keadaan kosong, galat, dan ajakan masuk.
- `StatusLabel`: status dengan ikon dan teks.
- `PrimaryButton(onPressed: Future<void> Function()?)`: mengunci diri selama proses berjalan.
- `ContentWidth`: memusatkan isi dan membatasi lebar.

## Teks

Bahasa Indonesia, kalimat biasa (huruf kapital hanya di awal kalimat dan nama). Tombol memakai kata kerja yang
jelas ("Buat janji", "Coba lagi"). Galat menyebut apa yang terjadi dan apa yang bisa dilakukan, tanpa meminta maaf.
Jam selalu WIB, ditulis `08.00` (titik). Data direktori dari OpenStreetMap selalu disertai
"© kontributor OpenStreetMap".
