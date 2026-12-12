# Design System — KlinikKu

Prinsip: **minimalis, cepat dipakai staf yang sibuk, mudah dibaca pasien.** Satu aksi utama per layar,
warna hanya untuk hal yang perlu perhatian.

## Warna

| Token | Nilai | Pakai untuk |
|---|---|---|
| `primary` | warna klinik (default `#0E7490` Teal Medis) | tombol utama, item terpilih, FAB |
| background | `#FFFFFF` | latar semua layar |
| surface soft | `#F3F5F7` | kartu, chip, daftar (tanpa border) |
| outlineVariant | dari `ColorScheme.fromSeed` | border field form, divider |

8 pilihan warna klinik (`clinicColors` di `lib/app.dart`) semuanya lolos kontras 4.5:1 dengan teks putih.
Mode gelap dibuat otomatis dari warna yang sama.

### Status janji (titik + teks, tidak bergantung warna saja)

| Status | Warna |
|---|---|
| Menunggu | `#B45309` |
| Terkonfirmasi | `#1D4ED8` |
| Antre | `#7E22CE` |
| Diperiksa | `#0E7490` |
| Selesai | `#047857` |
| Batal | `#B91C1C` |

## Tipografi

Font sistem Material 3 (Roboto di Android, SF di iOS). Tidak ada font tambahan, jadi aplikasi lebih ringan dan offline.
Judul layar `titleLarge` w600, label seksi `labelLarge` abu, angka penting `headlineSmall` w700.

## Komponen (`lib/core/widgets.dart`)

| Komponen | Aturan |
|---|---|
| Card | radius 12, isi abu muda, tanpa border/bayangan |
| Field form | outline tipis, radius 12, label mengambang |
| Tombol | tinggi 48 (target sentuh ≥ 44), radius 12 |
| `Pill` / `StatusChip` | titik 8px + teks berwarna |
| `SectionTitle` | label kecil abu, bukan judul tebal |
| `Metric` | angka + label, tanpa ikon dekoratif |
| `EmptyView` | ikon + judul + pesan singkat |

## Pola layar

- Dashboard: 1 kartu ringkas (janji, antre, selesai, pendapatan); banner kuning muncul **hanya** jika ada janji
  yang perlu dikonfirmasi.
- Form panjang (booking): tombol konfirmasi menempel di bawah, selalu terlihat.
- Navigasi bawah maksimal 5 tab, isi sesuai peran.

Alternatif yang ditolak: Neumorphism (kontras rendah, sulit untuk pengguna lansia) dan header berwarna penuh
(memakan ruang layar tanpa menambah informasi).
