-- Pembantu tes pgTAP untuk semua berkas tes.
--
-- Berkas ini sengaja diakhiri COMMIT (bukan ROLLBACK): skema `tests` dan akun tetap harus tetap ada
-- saat berkas tes lain dijalankan (pg_prove menjalankan berkas menurut abjad, satu koneksi per berkas).
-- Isinya idempoten, jadi aman dijalankan berulang. Hanya untuk database lokal; skema `tests` tidak
-- diekspos API (lihat `api.schemas` di config.toml) dan tidak dibuat oleh migrasi.
--
-- HANYA UNTUK DATABASE LOKAL; jangan jalankan `supabase test db --linked` (berkas ini membuat akun dan
-- klinik uji secara permanen).
--
-- Fungsi tests.* hanya bisa dijalankan pemilik (postgres) dan authenticated, tidak oleh PUBLIC/anon.
-- Setelah tests.anon(), lakukan `reset role;` sebelum memanggil tests.* berikutnya.
begin;

create extension if not exists pgtap with schema extensions;

create schema if not exists tests;
revoke all on schema tests from public, anon;
grant usage on schema tests to authenticated;

-- Akun tetap. `doctor_a` dan `doctor_a2` praktik di klinik milik `clinic_a`; `doctor_b` di klinik `clinic_b`.
create or replace function tests.uid(p_name text) returns uuid
language plpgsql immutable set search_path = '' as $$
begin
  return case p_name
    when 'patient_a' then 'a0000000-0000-4000-8000-000000000001'
    when 'patient_b' then 'a0000000-0000-4000-8000-000000000002'
    when 'clinic_a'  then 'a0000000-0000-4000-8000-000000000011'
    when 'clinic_b'  then 'a0000000-0000-4000-8000-000000000012'
    when 'doctor_a'  then 'a0000000-0000-4000-8000-000000000021'
    when 'doctor_a2' then 'a0000000-0000-4000-8000-000000000022'
    when 'doctor_b'  then 'a0000000-0000-4000-8000-000000000023'
    when 'admin'     then 'a0000000-0000-4000-8000-000000000031'
  end::uuid;
end $$;

-- Masuk sebagai akun tertentu. `p_amr` berisi metode login, mis. '{password,totp}' atau '{otp,totp}'.
create or replace function tests.login(p_uid uuid, p_aal text default 'aal1', p_amr text[] default '{otp}')
returns void language plpgsql set search_path = '' as $$
begin
  perform set_config('request.jwt.claims', json_build_object(
    'sub', p_uid, 'role', 'authenticated', 'aud', 'authenticated', 'aal', p_aal,
    'amr', (select coalesce(json_agg(json_build_object('method', m, 'timestamp', 1700000000)), '[]'::json)
            from unnest(p_amr) as m)
  )::text, true);
  perform set_config('request.jwt.claim.sub', p_uid::text, true);
  set local role authenticated;
end $$;

-- Menjadi tamu (tanpa login).
create or replace function tests.anon() returns void language plpgsql set search_path = '' as $$
begin
  perform set_config('request.jwt.claims', json_build_object('role', 'anon')::text, true);
  perform set_config('request.jwt.claim.sub', '', true);
  set local role anon;
end $$;

-- Mengganti private.clock() di dalam transaksi tes (ikut batal saat ROLLBACK). Peran aktif dipulihkan.
create or replace function tests.set_clock(p_at timestamptz) returns void
language plpgsql set search_path = '' as $$
declare
  v_role text := current_user;
begin
  reset role;
  execute format(
    'create or replace function private.clock() returns timestamptz language sql stable set search_path = %L as %L',
    '', format('select %L::timestamptz', p_at));
  execute format('set local role %I', v_role);
end $$;

revoke all on all functions in schema tests from public, anon, authenticated;
grant execute on function tests.uid(text), tests.login(uuid, text, text[]), tests.anon(),
  tests.set_clock(timestamptz) to authenticated;

-- Pembantu internal: akun auth minimal yang tidak memicu galat NULL di GoTrue/Studio.
create or replace function tests._user(p_id uuid, p_email text) returns void
language sql set search_path = '' as $$
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
    email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
    reauthentication_token)
  values (p_id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', p_email, '',
    now(), '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '', '', '', '', '')
  on conflict (id) do nothing;
$$;
revoke all on function tests._user(uuid, text) from public, anon, authenticated;

select tests._user(tests.uid(n), n || '@uji.klinikku.invalid')
from unnest(array['patient_a','patient_b','clinic_a','clinic_b','doctor_a','doctor_a2','doctor_b','admin']) as n;

update public.profiles p set
  role = case when n like 'patient%' then 'user' when n like 'clinic%' then 'clinic'
              when n like 'doctor%' then 'doctor' else 'admin' end,
  full_name = 'Uji ' || n, phone = '081200000000', consent_at = now()
from unnest(array['patient_a','patient_b','clinic_a','clinic_b','doctor_a','doctor_a2','doctor_b','admin']) as n
where p.id = tests.uid(n);

insert into public.specialties (name) values ('Umum'), ('Anak'), ('Gigi') on conflict (name) do nothing;

insert into public.clinics (id, owner_id, name, kind, address, district, phone, description,
  opening_hours, status, license_expires_on)
values
  ('c0000000-0000-4000-8000-00000000000a', tests.uid('clinic_a'), 'Contoh Klinik Uji Alfa', 'pratama',
   'Jl. Contoh Uji No. 1', 'Medan Baru', '0610000001', 'Klinik fiktif untuk tes',
   '{"1":[["08:00","20:00"]],"2":[["08:00","20:00"]],"3":[["08:00","20:00"]],"4":[["08:00","20:00"]],"5":[["08:00","20:00"]],"6":[["08:00","20:00"]],"7":[["08:00","20:00"]]}',
   'approved', '2099-12-31'),
  ('c0000000-0000-4000-8000-00000000000b', tests.uid('clinic_b'), 'Contoh Klinik Uji Beta', 'utama',
   'Jl. Contoh Uji No. 2', 'Medan Johor', '0610000002', 'Klinik fiktif untuk tes',
   '{"7":[["09:00","12:00"]]}', 'approved', '2099-12-31')
on conflict (id) do update set owner_id = excluded.owner_id, name = excluded.name, kind = excluded.kind,
  address = excluded.address, district = excluded.district, phone = excluded.phone,
  description = excluded.description, opening_hours = excluded.opening_hours, status = excluded.status,
  status_reason = null, license_expires_on = excluded.license_expires_on;

insert into public.clinic_licenses (clinic_id, license_no, nib, pj_name, pj_sip, pj_sip_expires_on,
  contact_name, contact_phone, declared_at)
values
  ('c0000000-0000-4000-8000-00000000000a', 'UJI/IZIN/A', '9000000000001', 'dr. Uji PJ Alfa', 'UJI/SIP/PJ-A',
   '2099-12-31', 'Uji Kontak A', '081200000011', now()),
  ('c0000000-0000-4000-8000-00000000000b', 'UJI/IZIN/B', '9000000000002', 'dr. Uji PJ Beta', 'UJI/SIP/PJ-B',
   '2099-12-31', 'Uji Kontak B', '081200000012', now())
on conflict (clinic_id) do nothing;

insert into public.doctors (id, clinic_id, user_id, name, specialty_id, fee, slot_minutes, bio, status)
values
  ('d0000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a', tests.uid('doctor_a'),
   'dr. Uji Andalas', (select id from public.specialties where name = 'Anak'), 150000, 15, 'Dokter fiktif', 'approved'),
  ('d0000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-00000000000a', tests.uid('doctor_a2'),
   'dr. Uji Andara', (select id from public.specialties where name = 'Umum'), 100000, 15, 'Dokter fiktif', 'approved'),
  ('d0000000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-00000000000b', tests.uid('doctor_b'),
   'drg. Uji Bestari', (select id from public.specialties where name = 'Gigi'), 200000, 30, 'Dokter fiktif', 'approved')
on conflict (id) do update set clinic_id = excluded.clinic_id, user_id = excluded.user_id, name = excluded.name,
  specialty_id = excluded.specialty_id, fee = excluded.fee, slot_minutes = excluded.slot_minutes,
  status = excluded.status, status_reason = null;

insert into public.doctor_licenses (doctor_id, email, sip, sip_expires_on)
values
  ('d0000000-0000-4000-8000-000000000001', 'doctor_a@uji.klinikku.invalid', 'UJI/SIP/A', '2099-12-31'),
  ('d0000000-0000-4000-8000-000000000002', 'doctor_a2@uji.klinikku.invalid', 'UJI/SIP/A2', '2099-12-31'),
  ('d0000000-0000-4000-8000-000000000003', 'doctor_b@uji.klinikku.invalid', 'UJI/SIP/B', '2099-12-31')
on conflict (doctor_id) do nothing;

select plan(1);
select is(
  (select count(*)::int from public.profiles where id in (
    select tests.uid(n) from unnest(array['patient_a','patient_b','clinic_a','clinic_b','doctor_a','doctor_a2','doctor_b','admin']) n)),
  8, 'akun tetap tes tersedia');
select * from finish();

commit;
