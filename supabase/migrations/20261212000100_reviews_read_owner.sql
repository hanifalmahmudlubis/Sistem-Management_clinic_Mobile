-- Klinik ybs. membaca ulasannya sendiri (spec §5: ulasan "balas").
--
-- Sebelumnya klinik hanya membaca ulasan lewat kebijakan publik (klinik approved DAN izin masih berlaku). Begitu izin
-- kedaluwarsa, layar "Ulasan pasien" menjadi kosong padahal reply_review masih menerima balasan. Kebijakan ini
-- memberi pemilik klinik approved (sesi kuat) akses baca ke ulasannya yang tidak disembunyikan. Klinik yang
-- dibekukan tetap tidak membaca ulasan (spec §7), dan hak kolom tidak berubah (identitas pengulas tertutup).
create policy reviews_read_owner on public.reviews for select to authenticated
  using (hidden_at is null and clinic_id = (select private.my_active_clinic()));
