-- Data contoh untuk database LOKAL saja (`npx supabase db reset`).
--
-- PERINGATAN: berkas ini membuat akun contoh untuk setiap peran, termasuk admin, dengan password yang
-- tertulis di sini. Siapa pun yang tahu password ini bisa masuk lalu mendaftarkan authenticator sendiri,
-- sehingga mendapat akses penuh peran tersebut. Authenticator BUKAN perlindungan bagi akun contoh ini.
-- Jangan pernah menjalankannya ke proyek Supabase sungguhan (jangan pakai `db push --include-seed`).
--
-- Penjaga di bawah membatalkan seed bila database tidak tampak seperti stack lokal Supabase CLI:
-- stack lokal memakai `ssl = off` dan rahasia JWT demo publik yang sama untuk semua instalasi CLI.
-- Proyek hosted memakai SSL dan rahasia JWT sendiri, jadi seed gagal sebelum menulis apa pun.
--
-- Semua orang, klinik, dan nomor izin fiktif; nama klinik berawalan "Contoh". Tepat 10 akun per peran dan
-- 1 admin (dijaga tes supabase/tests/00_0_seed.test.sql). Password semua akun: KlinikKu-Lokal-2026
--   pasien1@contoh.test ... pasien10@contoh.test   (user; di aplikasi masuk lewat kode email, lihat Mailpit)
--   klinik1@contoh.test ... klinik10@contoh.test   (clinic; klinikN mengelola klinik ke-N)
--   dokter1@contoh.test ... dokter10@contoh.test   (doctor; dokterN praktik di klinik ke-N)
--   admin@contoh.test                              (admin)
-- Akun mitra (klinik, dokter, admin) diminta mendaftarkan authenticator (TOTP) pada login pertama.

do $$
begin
  if current_setting('ssl') <> 'off'
     or coalesce(current_setting('app.settings.jwt_secret', true), '')
        <> 'super-secret-jwt-token-with-at-least-32-characters-long' then
    raise exception using errcode = 'P0001',
      message = 'seed_not_local: seed.sql hanya untuk stack lokal Supabase CLI';
  end if;
end $$;

insert into public.specialties (name) values
  ('Umum'), ('Anak'), ('Gigi'), ('Kandungan'), ('Penyakit Dalam'), ('Kulit dan Kelamin'), ('Mata'), ('THT'),
  ('Saraf'), ('Jantung'), ('Paru'), ('Gizi Klinik');

-- Akun contoh ----------------------------------------------------------------------------------------------
-- Id tetap: ...01NN pasien, ...02NN klinik, ...03NN dokter, ...0401 admin.
create temp table seed_accounts (id uuid primary key, email text, role text, full_name text, phone text);

insert into seed_accounts
select ('5eed0000-0000-4000-8000-00000000' || v.grp || lpad(u.n::text, 2, '0'))::uuid,
       v.prefix || u.n || '@contoh.test', v.role, u.full_name, '08120000' || v.grp || lpad(u.n::text, 2, '0')
from (values ('01', 'pasien', 'user', array['Pasien Contoh Ayu', 'Pasien Contoh Bagas', 'Pasien Contoh Citra',
         'Pasien Contoh Dimas', 'Pasien Contoh Eka', 'Pasien Contoh Fajar', 'Pasien Contoh Gita',
         'Pasien Contoh Hendra', 'Pasien Contoh Intan', 'Pasien Contoh Joko']),
       ('02', 'klinik', 'clinic', array['Pengelola Contoh 1', 'Pengelola Contoh 2', 'Pengelola Contoh 3',
         'Pengelola Contoh 4', 'Pengelola Contoh 5', 'Pengelola Contoh 6', 'Pengelola Contoh 7',
         'Pengelola Contoh 8', 'Pengelola Contoh 9', 'Pengelola Contoh 10']),
       ('03', 'dokter', 'doctor', array['dr. Contoh Sari', 'dr. Contoh Budi, Sp.A', 'drg. Contoh Rina',
         'dr. Contoh Maya, Sp.OG', 'dr. Contoh Andi, Sp.PD', 'dr. Contoh Nadia, Sp.KK', 'dr. Contoh Rizky, Sp.M',
         'dr. Contoh Wulan, Sp.THT', 'dr. Contoh Yoga, Sp.N', 'dr. Contoh Lestari, Sp.JP'])
     ) as v (grp, prefix, role, names)
cross join lateral unnest(v.names) with ordinality as u (full_name, n);

insert into seed_accounts values
  ('5eed0000-0000-4000-8000-000000000401', 'admin@contoh.test', 'admin', 'Admin Contoh', '081200000401');

-- Trigger on_auth_user_created membuat profil 'user'; peran mitra diisi di bawah.
with new_users as (
  insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at,
    raw_app_meta_data, raw_user_meta_data, created_at, updated_at, confirmation_token, recovery_token,
    email_change, email_change_token_new, email_change_token_current, phone_change, phone_change_token,
    reauthentication_token)
  select id, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', email,
    extensions.crypt('KlinikKu-Lokal-2026', extensions.gen_salt('bf')), now(),
    '{"provider":"email","providers":["email"]}', '{}', now(), now(), '', '', '', '', '', '', '', ''
  from seed_accounts
  returning id, email
)
insert into auth.identities (id, user_id, provider_id, provider, identity_data, last_sign_in_at, created_at, updated_at)
select gen_random_uuid(), id, id::text, 'email',
  jsonb_build_object('sub', id::text, 'email', email, 'email_verified', true), now(), now(), now()
from new_users;

update public.profiles p set role = a.role, full_name = a.full_name, phone = a.phone,
  consent_at = case when a.role = 'user' then now() end
from seed_accounts a
where p.id = a.id;

-- Data kesehatan beberapa pasien.
insert into public.health_profiles (user_id, birth_date, gender, allergies) values
  ('5eed0000-0000-4000-8000-000000000101', '1995-03-14', 'P', 'Penisilin'),
  ('5eed0000-0000-4000-8000-000000000102', '1988-11-02', 'L', null),
  ('5eed0000-0000-4000-8000-000000000103', '2001-07-25', 'P', 'Udang');

-- Klinik dan dokter: satu baris = klinik ke-n, dokter ke-n, pengelola klinikN, akun dokterN -------------------
create temp table seed_practice (n int primary key, clinic text, kind text, street text, district text,
  lat double precision, lng double precision, specialty text, fee int, days int[], start_time time, end_time time);

insert into seed_practice values
  (1,  'Contoh Klinik Sehat Bersama',  'pratama', 'Jl. Contoh Raya No. 10',     'Medan Baru',     3.5770, 98.6560, 'Umum',              100000, '{1,2,3,4,5}', '08:00', '12:00'),
  (2,  'Contoh Klinik Keluarga Johor', 'utama',   'Jl. Contoh Lestari No. 22',  'Medan Johor',    3.5300, 98.6700, 'Anak',              200000, '{1,2,3,4,5}', '09:00', '13:00'),
  (3,  'Contoh Klinik Gigi Petisah',   'pratama', 'Jl. Contoh Anggrek No. 3',   'Medan Petisah',  3.5920, 98.6660, 'Gigi',              175000, '{1,3,5}',     '16:00', '20:00'),
  (4,  'Contoh Klinik Ibu Helvetia',   'utama',   'Jl. Contoh Melati No. 4',    'Medan Helvetia', 3.6150, 98.6350, 'Kandungan',         250000, '{2,4,6}',     '09:00', '12:00'),
  (5,  'Contoh Klinik Medika Selayang','utama',   'Jl. Contoh Kenanga No. 5',   'Medan Selayang', 3.5550, 98.6300, 'Penyakit Dalam',    225000, '{1,2,4,5}',   '14:00', '18:00'),
  (6,  'Contoh Klinik Kulit Polonia',  'pratama', 'Jl. Contoh Cempaka No. 6',   'Medan Polonia',  3.5650, 98.6750, 'Kulit dan Kelamin', 180000, '{2,3,4}',     '10:00', '15:00'),
  (7,  'Contoh Klinik Mata Sunggal',   'utama',   'Jl. Contoh Flamboyan No. 7', 'Medan Sunggal',  3.5850, 98.6200, 'Mata',              190000, '{1,3,5,6}',   '08:00', '11:00'),
  (8,  'Contoh Klinik THT Timur',      'pratama', 'Jl. Contoh Teratai No. 8',   'Medan Timur',    3.6100, 98.6850, 'THT',               170000, '{1,2,3,4,5}', '17:00', '20:00'),
  (9,  'Contoh Klinik Saraf Amplas',   'utama',   'Jl. Contoh Bougenville No. 9','Medan Amplas',  3.5400, 98.7150, 'Saraf',             260000, '{2,4}',       '13:00', '17:00'),
  (10, 'Contoh Klinik Jantung Marelan','utama',   'Jl. Contoh Dahlia No. 11',   'Medan Marelan',  3.6900, 98.6550, 'Jantung',           300000, '{3,5,6}',     '08:00', '12:00');

insert into public.clinics (id, owner_id, name, kind, address, district, lat, lng, phone, description,
  opening_hours, status, license_expires_on)
select ('5eed0000-0000-4000-8000-000000000c' || lpad(n::text, 2, '0'))::uuid,
  ('5eed0000-0000-4000-8000-0000000002' || lpad(n::text, 2, '0'))::uuid,
  clinic, kind, street, district, lat, lng, '06100001' || lpad(n::text, 2, '0'),
  'Klinik fiktif untuk pengembangan lokal.',
  (select jsonb_object_agg(d::text, jsonb_build_array(jsonb_build_array(
     to_char(start_time, 'HH24:MI'), to_char(end_time, 'HH24:MI')))) from unnest(days) d),
  'approved', current_date + 365
from seed_practice;

insert into public.clinic_licenses (clinic_id, license_no, nib, pj_name, pj_sip, pj_sip_expires_on,
  contact_name, contact_phone, declared_at)
select ('5eed0000-0000-4000-8000-000000000c' || lpad(p.n::text, 2, '0'))::uuid,
  'CONTOH/IZIN/' || lpad(p.n::text, 3, '0'), lpad(p.n::text, 13, '0'), a.full_name,
  'CONTOH/SIP/PJ' || lpad(p.n::text, 2, '0'), current_date + 400, o.full_name, o.phone, now()
from seed_practice p
join seed_accounts a on a.email = 'dokter' || p.n || '@contoh.test'
join seed_accounts o on o.email = 'klinik' || p.n || '@contoh.test';

insert into public.doctors (id, clinic_id, user_id, name, specialty_id, fee, slot_minutes, bio, status, verified_at)
select ('5eed0000-0000-4000-8000-000000000d' || lpad(p.n::text, 2, '0'))::uuid,
  ('5eed0000-0000-4000-8000-000000000c' || lpad(p.n::text, 2, '0'))::uuid,
  a.id, a.full_name, s.id, p.fee, 30, 'Dokter fiktif untuk pengembangan lokal.', 'approved', now()
from seed_practice p
join seed_accounts a on a.email = 'dokter' || p.n || '@contoh.test'
join public.specialties s on s.name = p.specialty;

insert into public.doctor_licenses (doctor_id, email, sip, sip_expires_on)
select ('5eed0000-0000-4000-8000-000000000d' || lpad(n::text, 2, '0'))::uuid,
  'dokter' || n || '@contoh.test', 'CONTOH/SIP/D' || lpad(n::text, 2, '0'), current_date + 500
from seed_practice;

insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
select ('5eed0000-0000-4000-8000-000000000d' || lpad(n::text, 2, '0'))::uuid, d, start_time, end_time
from seed_practice cross join lateral unnest(days) d;

drop table seed_practice;
drop table seed_accounts;
