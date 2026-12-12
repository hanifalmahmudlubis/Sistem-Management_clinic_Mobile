-- Menjadikan SATU akun yang sudah ada sebagai admin KlinikKu.
--
-- PERINGATAN: ini skrip manual untuk pemilik proyek, BUKAN migrasi. Jalankan hanya untuk akun Anda sendiri,
-- di Supabase SQL editor (peran postgres) atau lewat psql. Jangan pernah menaruhnya di supabase/migrations
-- dan jangan menjalankannya untuk akun orang lain.
--
-- Sebelum menjalankan:
--   1. Daftar sebagai mitra di aplikasi (email + password) dan verifikasi emailnya.
--   2. Daftarkan authenticator (TOTP) sampai berhasil. Skrip menolak akun tanpa TOTP terverifikasi.
--   3. Gunakan akun khusus admin: akun yang sudah punya profil pasien, klinik, atau tertaut sebagai dokter ditolak.
--
-- Cara pakai: ganti GANTI_DENGAN_EMAIL_ANDA di bawah dengan email akun Anda, lalu jalankan seluruh blok.
--
-- Sesudahnya: keluar, lalu masuk lewat "Masuk sebagai mitra" (email + password), isi kode authenticator, dan
-- buka tab Akun > Panel admin. Peran admin hanya berlaku pada sesi password + authenticator (aal2).
-- Skrip ini menulis satu baris ke audit_logs (action = 'admin_promoted', pelaku kosong karena dijalankan
-- di luar aplikasi). Mencabut peran: update public.profiles set role = 'user' where id = '<id akun>';

do $$
declare
  v_email constant text := 'GANTI_DENGAN_EMAIL_ANDA';
  v_id uuid;
  v_role text;
  v_consent timestamptz;
begin
  select u.id into v_id from auth.users u
  where lower(u.email) = lower(v_email) and u.email_confirmed_at is not null;
  if v_id is null then
    raise exception 'Akun % tidak ditemukan atau emailnya belum terverifikasi.', v_email;
  end if;

  select p.role, p.consent_at into v_role, v_consent from public.profiles p where p.id = v_id;
  if v_role is null then
    raise exception 'Akun % belum punya profil. Masuk sekali lewat aplikasi lebih dulu.', v_email;
  end if;
  if v_role = 'admin' then
    raise notice 'Akun % sudah admin; tidak ada perubahan.', v_email;
    return;
  end if;
  if v_role <> 'user' or v_consent is not null
     or exists (select 1 from public.clinics c where c.owner_id = v_id)
     or exists (select 1 from public.doctors d where d.user_id = v_id) then
    raise exception 'Akun % sudah dipakai sebagai pasien, klinik, atau dokter. Pakai akun khusus admin.', v_email;
  end if;

  if not exists (select 1 from auth.mfa_factors f
                 where f.user_id = v_id and f.factor_type = 'totp' and f.status = 'verified') then
    raise exception 'Akun % belum mendaftarkan authenticator (TOTP). Daftarkan dulu, lalu jalankan ulang.', v_email;
  end if;

  update public.profiles set role = 'admin' where id = v_id;
  perform private.log('admin_promoted', 'user', v_id, 'make_admin.sql');
  raise notice 'Akun % kini admin.', v_email;
end $$;
