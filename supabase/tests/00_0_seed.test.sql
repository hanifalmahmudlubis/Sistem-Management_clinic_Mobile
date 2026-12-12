-- Isi seed.sql setelah `db reset`: tepat 10 pasien, 10 klinik, 10 dokter, 1 admin, 10 klinik dan 10 dokter approved.
-- Hanya baris milik seed (awalan id 5eed0000-) yang dihitung, sehingga akun tetap dari 00_helpers.sql (di-commit,
-- @uji.klinikku.invalid) dan sisa tes integrasi (@contoh.test berakhiran angka waktu) tidak memengaruhi hitungan.
-- Berkas ini sengaja berurutan sebelum 00_helpers.sql dan tidak bergantung padanya.
begin;
create extension if not exists pgtap with schema extensions;
select plan(16);

create temp table seed_profiles as
  select p.*, u.email, u.encrypted_password, u.email_confirmed_at from public.profiles p
  join auth.users u on u.id = p.id where p.id::text like '5eed0000-%';

select results_eq($$select role, count(*)::int from seed_profiles group by role order by role$$,
  $$values ('admin'::text, 1), ('clinic', 10), ('doctor', 10), ('user', 10)$$, 'tepat 10 per peran dan 1 admin');

-- Email persis seperti yang didokumentasikan.
select set_eq($$select email::text from seed_profiles$$,
  $$select p || n || '@contoh.test' from unnest(array['pasien', 'klinik', 'dokter']) p, generate_series(1, 10) n
    union all select 'admin@contoh.test'$$, 'daftar email seed');
-- Tidak ada akun contoh lain (mis. sisa seed lama) dengan pola email seed di luar id seed.
select is_empty($$select email::text from auth.users
  where email ~ '^(pasien|klinik|dokter|admin)[0-9]{0,2}@contoh\.test$' and id::text not like '5eed0000-%'$$,
  'tidak ada akun contoh lama');

select is((select count(*)::int from seed_profiles where email_confirmed_at is not null
  and encrypted_password = extensions.crypt('KlinikKu-Lokal-2026', encrypted_password)), 31,
  'semua akun terkonfirmasi dengan password lokal yang didokumentasikan');
select is((select count(*)::int from auth.identities i join seed_profiles p on p.id = i.user_id where i.provider = 'email'),
  31, 'semua akun punya identitas email (bisa masuk)');
select is((select count(*)::int from seed_profiles where role = 'user' and consent_at is not null and phone is not null),
  10, 'pasien sudah memberi persetujuan');
select is((select count(distinct full_name)::int from seed_profiles where role = 'user'), 10, 'nama pasien berbeda');

select is((select count(*)::int from public.clinics where id::text like '5eed0000-%'), 10, 'tepat 10 klinik seed');
select is((select count(*)::int from public.clinics c join seed_profiles p on p.id = c.owner_id and p.role = 'clinic'
  where c.id::text like '5eed0000-%' and c.status = 'approved' and c.name like 'Contoh %'
    and c.license_expires_on >= current_date), 10, '10 klinik approved, masing-masing punya akun klinik');
select is((select count(distinct district)::int from public.clinics where id::text like '5eed0000-%'), 10,
  '10 kecamatan berbeda');
select is((select count(*)::int from public.clinic_licenses where clinic_id::text like '5eed0000-%'
  and license_no like 'CONTOH/%' and nib ~ '^0{11}[0-9]{2}$' and declared_at is not null), 10, 'izin fiktif lengkap');
select is((select count(*)::int from public.doctors d join seed_profiles p on p.id = d.user_id and p.role = 'doctor'
  where d.id::text like '5eed0000-%' and d.status = 'approved' and d.verified_at is not null), 10,
  '10 dokter approved, masing-masing punya akun dokter');
select is((select count(distinct clinic_id)::int from public.doctors where id::text like '5eed0000-%'), 10,
  'satu dokter per klinik');
select is((select count(distinct specialty_id)::int from public.doctors where id::text like '5eed0000-%'), 10,
  'spesialisasi berbeda');
select is((select count(*)::int from public.doctor_licenses l join public.doctors d on d.id = l.doctor_id
  join seed_profiles p on p.id = d.user_id where l.email = p.email), 10, 'email lisensi dokter sama dengan akunnya');
select is((select count(*)::int from (select doctor_id from public.doctor_sessions
  where doctor_id::text like '5eed0000-%' group by doctor_id having count(distinct weekday) >= 2) x), 10,
  'setiap dokter punya jadwal beberapa hari');

select * from finish();
rollback;
