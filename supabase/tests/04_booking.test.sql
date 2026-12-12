begin;
select plan(150);

-- Jumat 11 Desember 2026, 00.30 WIB; di UTC masih Kamis 10 Desember.
select tests.set_clock('2026-12-10 17:30:00+00');

-- Persiapan ------------------------------------------------------------------------------------------
create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;

-- Pasien tambahan (profil lengkap) dan satu akun tanpa profil.
select tests._user('b8000000-0000-4000-8000-000000000003', 'pasien3.booking@uji.klinikku.invalid');
select tests._user('b8000000-0000-4000-8000-000000000004', 'pasien4.booking@uji.klinikku.invalid');
select tests._user('b8000000-0000-4000-8000-000000000009', 'tanpaprofil.booking@uji.klinikku.invalid');
update public.profiles set full_name = 'Uji Pasien Tiga', phone = '081200000093', consent_at = now()
where id = 'b8000000-0000-4000-8000-000000000003';
update public.profiles set full_name = 'Uji Pasien Empat', phone = '081200000094', consent_at = now()
where id = 'b8000000-0000-4000-8000-000000000004';
insert into vals values ('p3', 'b8000000-0000-4000-8000-000000000003'), ('p4', 'b8000000-0000-4000-8000-000000000004'),
  ('nop', 'b8000000-0000-4000-8000-000000000009');

-- Jadwal: dokter A dan A2 (15 menit) setiap hari 08-12; dokter B (30 menit) Kamis 09-10, Jumat 09-12 dan
-- 13-15, Minggu 09-10, Senin 09-10.
delete from public.doctor_sessions where doctor_id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
select 'd0000000-0000-4000-8000-000000000001'::uuid, w, '08:00'::time, '12:00'::time from generate_series(1, 7) w;
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time) values
  ('d0000000-0000-4000-8000-000000000003', 4, '09:00', '10:00'),
  ('d0000000-0000-4000-8000-000000000003', 5, '09:00', '12:00'),
  ('d0000000-0000-4000-8000-000000000003', 5, '13:00', '15:00'),
  ('d0000000-0000-4000-8000-000000000003', 7, '09:00', '10:00'),
  ('d0000000-0000-4000-8000-000000000003', 1, '09:00', '10:00');

-- Hak dasar ------------------------------------------------------------------------------------------
select ok(not has_table_privilege('authenticated', 'public.appointments', 'INSERT'), 'janji tidak bisa disisipkan langsung');
select ok(not has_table_privilege('authenticated', 'public.appointments', 'UPDATE'), 'janji tidak bisa diubah langsung');
select ok(not has_table_privilege('anon', 'public.appointments', 'SELECT'), 'tamu tidak punya hak baca janji');
select ok(not has_table_privilege('authenticated', 'public.patient_codes', 'SELECT'), 'kode pasien (hash) tidak terbaca lewat API');
select ok(not has_table_privilege('authenticated', 'public.queue_states', 'INSERT'), 'antrean tidak bisa ditulis langsung');
select ok(not has_table_privilege('authenticated', 'public.notifications', 'INSERT'), 'notifikasi tidak bisa disisipkan langsung');
select ok(not exists (select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
                      where n.nspname = 'public' and p.proname = 'reschedule' and p.pronargs <> 2),
  'ubah jadwal hanya menerima id janji dan jam baru: dokter tidak bisa diganti');

-- save_doctor_sessions -------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"08:00","end":"12:00"},{"weekday":1,"start":"13:00","end":"16:00"}]')$$,
  'klinik menyimpan jadwal dokter sekaligus');
select results_eq(
  $$select weekday::int, start_time, end_time from public.doctor_sessions
    where doctor_id = 'd0000000-0000-4000-8000-000000000002' order by weekday, start_time$$,
  $$values (1, '08:00'::time, '12:00'::time), (1, '13:00'::time, '16:00'::time)$$,
  'jadwal lama diganti seluruhnya');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"08:00","end":"12:00"},{"weekday":1,"start":"11:00","end":"13:00"}]')$$,
  'P0001', 'schedule_overlap', 'sesi yang bertumpuk pada hari yang sama ditolak');
select is((select count(*)::int from public.doctor_sessions where doctor_id = 'd0000000-0000-4000-8000-000000000002'), 2,
  'jadwal lama tetap utuh bila penyimpanan gagal');
select lives_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"08:00","end":"12:00"},{"weekday":1,"start":"12:00","end":"13:00"}]')$$,
  'sesi yang bersambung (bukan bertumpuk) diterima');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"8:00","end":"12:00"}]')$$, 'P0001', 'invalid_schedule', 'jam bukan HH:MM ditolak');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"12:00","end":"12:00"}]')$$, 'P0001', 'invalid_schedule', 'jam mulai harus sebelum jam selesai');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":8,"start":"08:00","end":"12:00"}]')$$, 'P0001', 'invalid_schedule', 'hari di luar 1..7 ditolak');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '{"weekday":1,"start":"08:00","end":"12:00"}')$$, 'P0001', 'invalid_schedule', 'isian bukan daftar ditolak');
reset role;
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000002', 1, '11:00', '12:30')$$, '23P01', null,
  'sesi bertumpuk ditolak batasan database (juga untuk penulis selain RPC)');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002', '[]')$$,
  'P0001', 'forbidden', 'klinik lain tidak bisa mengubah jadwal dokter');
select tests.login(tests.uid('clinic_a'), 'aal2', '{otp,totp}');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002', '[]')$$,
  'P0001', 'forbidden', 'klinik tanpa password tidak bisa mengubah jadwal');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002', '[]')$$,
  'P0001', 'forbidden', 'pasien tidak bisa mengubah jadwal');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000002',
  '[{"weekday":1,"start":"08:00","end":"12:00"},{"weekday":2,"start":"08:00","end":"12:00"},
    {"weekday":3,"start":"08:00","end":"12:00"},{"weekday":4,"start":"08:00","end":"12:00"},
    {"weekday":5,"start":"08:00","end":"12:00"},{"weekday":6,"start":"08:00","end":"12:00"},
    {"weekday":7,"start":"08:00","end":"12:00"}]')$$, 'jadwal seminggu tersimpan');
select is((select count(*)::int from public.doctor_sessions where doctor_id = 'd0000000-0000-4000-8000-000000000002'), 7,
  'tujuh sesi tersimpan');

-- Slot -----------------------------------------------------------------------------------------------
reset role;
select is(private.today(), '2026-12-11'::date, 'pukul 17.30 UTC tanggal 10 sudah tanggal 11 di WIB');
select tests.anon();
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')), 10,
  'tamu melihat slot Jumat dari dua sesi dokter B');
select results_eq(
  $$select starts_at, ends_at from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11') limit 2$$,
  $$values ('2026-12-11 02:00+00'::timestamptz, '2026-12-11 02:30+00'::timestamptz),
           ('2026-12-11 02:30+00'::timestamptz, '2026-12-11 03:00+00'::timestamptz)$$,
  'slot mengikuti jam sesi WIB dan durasi 30 menit');
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-10')$$,
  'Kamis 10 Desember sudah lewat di WIB walau di UTC masih tanggal 10');
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2027-01-10')), 2,
  'hari ke-30 masih bisa dipesan');
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2027-01-11')$$,
  'hari ke-31 tidak ditawarkan');
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', null)$$,
  'tanggal kosong tidak menghasilkan slot');
select throws_ok($$select id from public.appointments$$, '42501', null, 'tamu tidak membaca janji');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  '42501', null, 'tamu tidak bisa memesan');

reset role;
select tests.set_clock('2026-12-11 03:10:00+00');  -- 10.10 WIB
select tests.anon();
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')), 7,
  'jam yang sudah lewat atau sedang berjalan tidak ditawarkan');
select is((select min(starts_at) from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')),
  '2026-12-11 03:30+00'::timestamptz, 'slot pertama setelah jam server');
reset role;
select tests.set_clock('2026-12-10 17:30:00+00');

insert into public.doctor_time_off (doctor_id, from_date, to_date, note)
values ('d0000000-0000-4000-8000-000000000003', '2026-12-18', '2026-12-18', 'Uji cuti');
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-18')$$,
  'hari cuti tidak punya slot');
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-25')), 10,
  'Jumat setelah cuti kembali normal');

-- Tidak bisa dipesan: izin klinik, status dokter, SIP pada tanggal janji
update public.clinics set license_expires_on = '2026-12-10' where id = 'c0000000-0000-4000-8000-00000000000b';
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')$$,
  'klinik berizin kedaluwarsa tidak punya slot');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  'P0001', 'not_bookable', 'booking ke klinik berizin kedaluwarsa ditolak');
reset role;
update public.clinics set license_expires_on = '2099-12-31', status = 'submitted'
where id = 'c0000000-0000-4000-8000-00000000000b';
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')$$,
  'klinik yang belum disetujui tidak punya slot');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  'P0001', 'not_bookable', 'booking ke klinik yang belum disetujui ditolak');
reset role;
update public.clinics set status = 'approved' where id = 'c0000000-0000-4000-8000-00000000000b';
update public.doctors set status = 'pending' where id = 'd0000000-0000-4000-8000-000000000003';
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')$$,
  'dokter yang belum disetujui tidak punya slot');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  'P0001', 'not_bookable', 'booking ke dokter yang belum disetujui ditolak');
reset role;
update public.doctors set status = 'approved' where id = 'd0000000-0000-4000-8000-000000000003';
update public.doctor_licenses set sip_expires_on = '2026-12-20' where doctor_id = 'd0000000-0000-4000-8000-000000000003';
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-25')$$,
  'tanggal setelah SIP berakhir tidak punya slot');
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-14')), 2,
  'tanggal sebelum SIP berakhir tetap punya slot');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-25 02:00+00', null)$$,
  'P0001', 'not_bookable', 'booking setelah SIP berakhir ditolak');
reset role;
update public.doctor_licenses set sip_expires_on = '2099-12-31' where doctor_id = 'd0000000-0000-4000-8000-000000000003';

-- Booking --------------------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select lives_ok($$insert into vals select 'a1', public.book('d0000000-0000-4000-8000-000000000003',
  '2026-12-11 02:00+00', '  Sakit gigi  ')::text$$, 'pasien memesan slot sah');
select results_eq(
  $$select status, ends_at, clinic_id, patient_name, patient_phone, reschedule_count, is_walk_in
    from public.appointments where id = pg_temp.id('a1')$$,
  $$values ('confirmed'::text, '2026-12-11 02:30+00'::timestamptz, 'c0000000-0000-4000-8000-00000000000b'::uuid,
            'Uji patient_a'::text, '081200000000'::text, 0, false)$$,
  'janji langsung terkonfirmasi dengan nama dan telepon dari profil');
select matches((select booking_code from public.appointments where id = pg_temp.id('a1')),
  '^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{6}$', 'kode booking 6 karakter dari alfabet tanpa huruf mirip');
select is((select complaint from public.appointment_notes where appointment_id = pg_temp.id('a1')), 'Sakit gigi',
  'keluhan disimpan terpisah dan dirapikan');
select ok(not exists (select 1 from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')
                      where starts_at = '2026-12-11 02:00+00'), 'slot terisi tidak ditawarkan lagi');

select tests.login(tests.uid('patient_b'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  'P0001', 'slot_taken', 'slot terisi gagal slot_taken');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:10+00', null)$$,
  'P0001', 'slot_invalid', 'jam di tengah slot ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 01:00+00', null)$$,
  'P0001', 'slot_invalid', 'jam di luar sesi ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-10 02:00+00', null)$$,
  'P0001', 'slot_invalid', 'slot hari yang sudah lewat (WIB) ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2027-01-11 02:00+00', null)$$,
  'P0001', 'slot_invalid', 'slot lewat 30 hari ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-18 02:00+00', null)$$,
  'P0001', 'slot_invalid', 'slot pada hari cuti ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', null, null)$$,
  'P0001', 'slot_invalid', 'jam kosong ditolak');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:30+00', repeat('x', 1001))$$,
  'P0001', 'invalid_complaint', 'keluhan lebih dari 1000 karakter ditolak');
select throws_ok($$insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone,
  starts_at, ends_at) values ('c0000000-0000-4000-8000-00000000000b', 'd0000000-0000-4000-8000-000000000003', auth.uid(),
  'Uji', '081200000000', '2026-12-11 02:00+00', '2026-12-11 02:30+00')$$, '42501', null,
  'booking lewat sisip langsung ditolak');
select throws_ok($$update public.appointments set status = 'cancelled' where id = pg_temp.id('a1')$$, '42501', null,
  'pasien tidak mengubah janji langsung');
select lives_ok($$insert into vals select 'b1', public.book('d0000000-0000-4000-8000-000000000003',
  '2026-12-11 04:00+00', 'Gusi bengkak')::text$$, 'pasien B memesan jam 11.00');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:30+00', null)$$,
  'P0001', 'forbidden', 'akun klinik tidak bisa memesan');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:30+00', null)$$,
  'P0001', 'forbidden', 'akun dokter tidak bisa memesan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:30+00', null)$$,
  'P0001', 'forbidden', 'admin tidak bisa memesan');
select tests.login(pg_temp.id('nop'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:30+00', null)$$,
  'P0001', 'forbidden', 'akun tanpa profil dan persetujuan tidak bisa memesan');

-- Durasi berubah 30 -> 45 menit saat 09.00-09.30, 10.00-10.30, dan 11.00-11.30 terisi
select tests.login(pg_temp.id('p4'));
insert into vals select 'p4tmp', public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 03:00+00', null)::text;
reset role;
update public.doctors set slot_minutes = 45 where id = 'd0000000-0000-4000-8000-000000000003';
select ok(not exists (select 1 from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')
                      where starts_at = '2026-12-11 02:00+00'), 'slot 09.00-09.45 yang bertumpuk tidak ditawarkan');
select results_eq(
  $$select starts_at from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')$$,
  $$values ('2026-12-11 06:00+00'::timestamptz), ('2026-12-11 06:45+00'::timestamptz)$$,
  'slot 45 menit yang bertumpuk sebagian (jam mulai berbeda) juga tidak ditawarkan');
select tests.login(pg_temp.id('p3'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:00+00', null)$$,
  'P0001', 'slot_taken', 'booking 09.00-09.45 yang bertumpuk dengan 09.00-09.30 gagal');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 02:45+00', null)$$,
  'P0001', 'slot_taken', 'booking 09.45-10.30 yang bertumpuk dengan 10.00-10.30 gagal');
reset role;
update public.doctors set slot_minutes = 30 where id = 'd0000000-0000-4000-8000-000000000003';
delete from public.appointment_notes where appointment_id = pg_temp.id('p4tmp');
delete from public.appointments where id = pg_temp.id('p4tmp');

-- Batas per user
select tests.login(tests.uid('patient_a'));
select lives_ok($$insert into vals select 'a2', public.book('d0000000-0000-4000-8000-000000000001',
  '2026-12-11 01:00+00', 'Demam')::text$$, 'janji kedua di klinik lain pada hari sama boleh');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000002', '2026-12-11 01:30+00', null)$$,
  'P0001', 'limit_daily', 'janji kedua pada klinik dan hari sama gagal limit_daily');
select lives_ok($$insert into vals select 'a3', public.book('d0000000-0000-4000-8000-000000000001',
  '2026-12-12 01:00+00', 'Kontrol')::text$$, 'janji ketiga pada hari lain boleh');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-14 02:00+00', null)$$,
  'P0001', 'limit_active', 'janji mendatang keempat gagal limit_active');

-- Matriks privasi §5 (janji, keluhan, profil kesehatan) ---------------------------------------------
select lives_ok($$insert into public.health_profiles (user_id, birth_date, gender, allergies)
  values (auth.uid(), '1990-05-01', 'P', 'Penisilin')$$, 'pasien A mengisi profil kesehatannya');
select tests.login(tests.uid('patient_b'));
select lives_ok($$insert into public.health_profiles (user_id, birth_date, gender, allergies)
  values (auth.uid(), '1985-01-02', 'L', null)$$, 'pasien B mengisi profil kesehatannya');
select throws_ok($$insert into public.health_profiles (user_id, gender) values (tests.uid('patient_a'), 'L')$$,
  '42501', null, 'pasien B tidak bisa menulis profil kesehatan pasien A');
select is_empty($$update public.health_profiles set allergies = 'diretas' where user_id = tests.uid('patient_a') returning user_id$$,
  'pasien B tidak bisa mengubah profil kesehatan pasien A');
select is_empty($$update public.appointment_notes set complaint = 'diretas' where appointment_id = pg_temp.id('a1') returning appointment_id$$,
  'pasien B tidak bisa mengubah keluhan pasien A');

-- Pasien ybs.
select tests.login(tests.uid('patient_a'));
select set_eq($$select id from public.appointments$$, $$select pg_temp.id(k) from unnest(array['a1','a2','a3']) k$$,
  'pasien A hanya membaca janjinya');
select set_eq($$select appointment_id from public.appointment_notes$$,
  $$select pg_temp.id(k) from unnest(array['a1','a2','a3']) k$$, 'pasien A hanya membaca keluhannya');
select results_eq($$select user_id, allergies from public.health_profiles$$,
  $$values (tests.uid('patient_a'), 'Penisilin'::text)$$, 'pasien A hanya membaca profil kesehatannya');
select isnt_empty($$update public.appointment_notes set complaint = 'Sakit gigi geraham' where appointment_id = pg_temp.id('a1') returning appointment_id$$,
  'pasien mengubah keluhannya sendiri');
select isnt_empty($$update public.health_profiles set allergies = 'Penisilin, udang' where user_id = auth.uid() returning user_id$$,
  'pasien mengubah profil kesehatannya sendiri');
select tests.login(tests.uid('patient_b'));
select set_eq($$select id from public.appointments$$, $$select pg_temp.id('b1')$$, 'pasien B tidak membaca janji pasien A');
select set_eq($$select appointment_id from public.appointment_notes$$, $$select pg_temp.id('b1')$$,
  'pasien B tidak membaca keluhan pasien A');

-- Klinik ybs.
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select set_eq($$select id from public.appointments$$, $$select pg_temp.id(k) from unnest(array['a1','b1']) k$$,
  'klinik B membaca janji di kliniknya saja');
select results_eq($$select patient_name, patient_phone, status from public.appointments where id = pg_temp.id('a1')$$,
  $$values ('Uji patient_a'::text, '081200000000'::text, 'confirmed'::text)$$, 'klinik membaca nama, telepon, status');
select is_empty($$select appointment_id from public.appointment_notes$$, 'klinik tidak membaca keluhan');
select is_empty($$select user_id from public.health_profiles$$, 'klinik tidak membaca profil kesehatan');
select throws_ok($$update public.appointments set status = 'completed'$$, '42501', null, 'klinik tidak mengubah janji langsung');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select set_eq($$select id from public.appointments$$, $$select pg_temp.id(k) from unnest(array['a2','a3']) k$$,
  'klinik A tidak membaca janji klinik B');
select is_empty($$select appointment_id from public.appointment_notes$$, 'klinik A tidak membaca keluhan');
select tests.login(tests.uid('clinic_b'), 'aal1', '{password}');
select is_empty($$select id from public.appointments$$, 'klinik tanpa authenticator tidak membaca janji');

-- Dokter ybs.
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select set_eq($$select id from public.appointments$$, $$select pg_temp.id(k) from unnest(array['a1','b1']) k$$,
  'dokter B membaca janji miliknya');
select set_eq($$select appointment_id from public.appointment_notes$$,
  $$select pg_temp.id(k) from unnest(array['a1','b1']) k$$, 'dokter B membaca keluhan pada janjinya');
select set_eq($$select user_id from public.health_profiles$$,
  $$values (tests.uid('patient_a')), (tests.uid('patient_b'))$$, 'dokter B membaca profil kesehatan pasien pada janjinya');
select is_empty($$update public.health_profiles set allergies = 'x' returning user_id$$, 'dokter tidak mengubah profil kesehatan');
select tests.login(tests.uid('doctor_b'), 'aal1', '{password}');
select is_empty($$select appointment_id from public.appointment_notes$$, 'dokter tanpa authenticator tidak membaca keluhan');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'dokter lain di klinik yang sama tidak membaca janji dokter A');
select is_empty($$select appointment_id from public.appointment_notes$$, 'dokter lain tidak membaca keluhan');
select is_empty($$select user_id from public.health_profiles$$, 'dokter lain tidak membaca profil kesehatan');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select set_eq($$select id from public.appointments$$, $$select pg_temp.id(k) from unnest(array['a2','a3']) k$$,
  'dokter A hanya membaca janji miliknya');

-- Admin dan tamu
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'admin tidak membaca janji');
select is_empty($$select appointment_id from public.appointment_notes$$, 'admin tidak membaca keluhan');
select is_empty($$select user_id from public.health_profiles$$, 'admin tidak membaca profil kesehatan');
select is_empty($$select id from public.notifications$$, 'admin tidak membaca notifikasi pasien');
select tests.anon();
select throws_ok($$select appointment_id from public.appointment_notes$$, '42501', null, 'tamu tidak membaca keluhan');
select throws_ok($$select user_id from public.health_profiles$$, '42501', null, 'tamu tidak membaca profil kesehatan');
select throws_ok($$select id from public.notifications$$, '42501', null, 'tamu tidak membaca notifikasi');
reset role;

-- Jendela dokter: sampai 24 jam setelah selesai
update public.appointments set status = 'completed', completed_at = '2026-12-09 19:00+00' where id = pg_temp.id('b1');
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select ok(pg_temp.id('b1') in (select appointment_id from public.appointment_notes),
  'dokter masih membaca keluhan 22,5 jam setelah selesai');
select ok(tests.uid('patient_b') in (select user_id from public.health_profiles),
  'dokter masih membaca profil kesehatan 22,5 jam setelah selesai');
reset role;
update public.appointments set completed_at = '2026-12-09 17:00+00' where id = pg_temp.id('b1');
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select ok(pg_temp.id('b1') not in (select appointment_id from public.appointment_notes),
  'dokter tidak membaca keluhan lebih dari 24 jam setelah selesai');
select ok(tests.uid('patient_b') not in (select user_id from public.health_profiles),
  'dokter tidak membaca profil kesehatan lebih dari 24 jam setelah selesai');
select ok(pg_temp.id('b1') in (select id from public.appointments), 'janjinya sendiri tetap terbaca dokter');
reset role;
update public.appointments set status = 'confirmed', completed_at = null where id = pg_temp.id('b1');

-- Ubah jadwal dan batal ------------------------------------------------------------------------------
select tests.set_clock('2026-12-10 23:59:00+00');  -- 121 menit sebelum 09.00 WIB
select tests.login(tests.uid('patient_a'));
select lives_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 03:00+00')$$, 'ubah jadwal 121 menit sebelum mulai');
select results_eq($$select starts_at, ends_at, reschedule_count, doctor_id from public.appointments where id = pg_temp.id('a1')$$,
  $$values ('2026-12-11 03:00+00'::timestamptz, '2026-12-11 03:30+00'::timestamptz, 1, 'd0000000-0000-4000-8000-000000000003'::uuid)$$,
  'jam baru, hitungan ubah bertambah, dokter sama');
select ok(exists (select 1 from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')
                  where starts_at = '2026-12-11 02:00+00'), 'slot lama dilepas pada langkah yang sama');

select tests.set_clock('2026-12-11 01:01:00+00');  -- 119 menit sebelum 10.00 WIB
select throws_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 03:30+00')$$, 'P0001', 'too_late',
  'ubah jadwal 119 menit sebelum mulai gagal');
select throws_ok($$select public.cancel_my_appointment(pg_temp.id('a1'))$$, 'P0001', 'too_late',
  'batal 119 menit sebelum mulai gagal');

select tests.set_clock('2026-12-10 17:30:00+00');
select throws_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 04:00+00')$$, 'P0001', 'slot_taken',
  'ubah ke slot yang terisi gagal');
select results_eq($$select starts_at, reschedule_count, status from public.appointments where id = pg_temp.id('a1')$$,
  $$values ('2026-12-11 03:00+00'::timestamptz, 1, 'confirmed'::text)$$, 'slot lama tetap terpegang saat slot baru terisi');
select tests.login(pg_temp.id('p3'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-11 03:00+00', null)$$,
  'P0001', 'slot_taken', 'orang lain tidak bisa mengambil slot lama yang masih terpegang');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 01:15+00')$$, 'P0001', 'slot_invalid',
  'jam yang hanya sah untuk dokter lain ditolak');
select throws_ok($$select public.reschedule(pg_temp.id('a2'), '2026-12-12 01:30+00')$$, 'P0001', 'limit_daily',
  'ubah jadwal ke hari yang sudah punya janji di klinik sama gagal');
select tests.login(tests.uid('patient_b'));
select throws_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 03:30+00')$$, 'P0001', 'not_found',
  'pasien lain tidak bisa mengubah janji pasien A');
select throws_ok($$select public.cancel_my_appointment(pg_temp.id('a1'))$$, 'P0001', 'not_found',
  'pasien lain tidak bisa membatalkan janji pasien A');
select tests.login(tests.uid('patient_a'));
select lives_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 03:30+00')$$, 'perubahan kedua berhasil');
select throws_ok($$select public.reschedule(pg_temp.id('a1'), '2026-12-11 06:00+00')$$, 'P0001', 'reschedule_limit',
  'perubahan ketiga gagal');

select tests.set_clock('2026-12-11 01:29:00+00');  -- 121 menit sebelum 10.30 WIB
select lives_ok($$select public.cancel_my_appointment(pg_temp.id('a1'))$$, 'batal 121 menit sebelum mulai');
select results_eq($$select status, cancel_reason from public.appointments where id = pg_temp.id('a1')$$,
  $$values ('cancelled'::text, 'Dibatalkan pasien'::text)$$, 'janji batal dengan alasan');
select throws_ok($$select public.cancel_my_appointment(pg_temp.id('a1'))$$, 'P0001', 'invalid_transition',
  'janji yang sudah batal tidak bisa dibatalkan lagi');
select ok(exists (select 1 from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-11')
                  where starts_at = '2026-12-11 03:30+00'), 'slot janji batal kembali ditawarkan');
select tests.set_clock('2026-12-10 17:30:00+00');

-- Janji batal langsung menutup akses dokter
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select ok(pg_temp.id('a1') not in (select appointment_id from public.appointment_notes),
  'dokter tidak membaca keluhan janji yang batal');
select ok(tests.uid('patient_a') not in (select user_id from public.health_profiles),
  'dokter tidak membaca profil kesehatan pasien yang janjinya batal');

-- Izin klinik kedaluwarsa tidak membatalkan janji ---------------------------------------------------
reset role;
update public.clinics set license_expires_on = '2026-12-10' where id = 'c0000000-0000-4000-8000-00000000000b';
select is((select status from public.appointments where id = pg_temp.id('b1')), 'confirmed',
  'janji yang ada tetap terkonfirmasi saat izin klinik kedaluwarsa');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select ok(pg_temp.id('b1') in (select id from public.appointments), 'klinik tetap melihat janjinya');
reset role;
update public.clinics set license_expires_on = '2099-12-31' where id = 'c0000000-0000-4000-8000-00000000000b';

-- Pembekuan membatalkan janji mendatang -------------------------------------------------------------
select tests.login(pg_temp.id('p3'));
select lives_ok($$insert into vals select 'p3b', public.book('d0000000-0000-4000-8000-000000000003',
  '2026-12-13 02:00+00', null)::text$$, 'pasien 3 memesan hari Minggu');
select tests.login(pg_temp.id('p4'));
select lives_ok($$insert into vals select 'p4b', public.book('d0000000-0000-4000-8000-000000000003',
  '2026-12-14 02:00+00', null)::text$$, 'pasien 4 memesan hari Senin');
reset role;
update public.appointments set status = 'in_progress' where id = pg_temp.id('b1');
update public.appointments set status = 'checked_in' where id = pg_temp.id('p3b');
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status, completed_at)
values ('e8000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000b',
  'd0000000-0000-4000-8000-000000000003', 'b8000000-0000-4000-8000-000000000003', 'Uji Pasien Tiga', '081200000093',
  '2026-12-09 02:00+00', '2026-12-09 02:30+00', 'completed', '2026-12-09 03:00+00');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.suspend_clinic('c0000000-0000-4000-8000-00000000000b', 'Uji pembekuan')$$,
  'admin membekukan klinik B');
reset role;
select results_eq(
  $$select status, cancel_reason from public.appointments
    where id in (pg_temp.id('b1'), pg_temp.id('p3b'), pg_temp.id('p4b')) order by starts_at$$,
  $$values ('cancelled'::text, 'Klinik sedang tidak melayani'::text), ('cancelled', 'Klinik sedang tidak melayani'),
           ('cancelled', 'Klinik sedang tidak melayani')$$,
  'janji in_progress, checked_in, dan confirmed dibatalkan dengan alasan pembekuan');
select is((select status from public.appointments where id = 'e8000000-0000-4000-8000-000000000001'), 'completed',
  'janji yang sudah selesai tidak diubah');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'klinik yang dibekukan langsung membaca nol janji');
select tests.login(tests.uid('patient_b'));
select results_eq($$select appointment_id, read_at is null from public.notifications$$,
  $$values (pg_temp.id('b1'), true)$$, 'pasien B mendapat notifikasi pembatalan');
select ok((select body from public.notifications where appointment_id = pg_temp.id('b1')) like '%Klinik sedang tidak melayani%',
  'notifikasi menyebut alasan');
select lives_ok($$update public.notifications set read_at = now()$$, 'pasien menandai notifikasi terbaca');
select throws_ok($$update public.notifications set title = 'x'$$, '42501', null, 'pasien tidak mengubah isi notifikasi');
select tests.login(pg_temp.id('p3'));
select results_eq($$select appointment_id from public.notifications$$, $$values (pg_temp.id('p3b'))$$,
  'pasien 3 hanya mendapat notifikasi janji mendatang, bukan janji yang sudah selesai');
select tests.login(tests.uid('patient_a'));
select is_empty($$select id from public.notifications$$, 'pasien A tidak membaca notifikasi pasien lain');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.reactivate_clinic('c0000000-0000-4000-8000-00000000000b', null)$$, 'klinik B aktif kembali');
reset role;
select is((select count(*)::int from public.appointments
           where id in (pg_temp.id('b1'), pg_temp.id('p3b'), pg_temp.id('p4b')) and status = 'cancelled'), 3,
  'aktif kembali tidak menghidupkan janji yang dibatalkan');
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-14')), 2,
  'slot yang dibatalkan pembekuan kembali kosong');

select * from finish();
rollback;
