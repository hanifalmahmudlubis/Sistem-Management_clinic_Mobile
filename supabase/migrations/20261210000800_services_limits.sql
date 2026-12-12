-- Batas daftar tarif (Tugas 11). Pemeriksaan lama `char_length(btrim(name)) between 2 and 100` hanya menghitung teks
-- sesudah spasi di tepi dibuang, jadi nama berisi ribuan spasi di tepi masih lolos dan tersimpan utuh.
-- Batas panjang kini juga berlaku pada teks aslinya, dan karakter kontrol (tab, baris baru, dst.) ditolak.
-- Rentang harga (0 sampai 100.000.000) sudah dijaga `services_price_check` dari migrasi sebelumnya.
alter table public.services
  add constraint services_name_raw_length check (char_length(name) <= 100),
  add constraint services_name_no_control check (name !~ '[[:cntrl:]]');
