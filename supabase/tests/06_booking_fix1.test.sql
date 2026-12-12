begin;
select plan(53);

-- Jumat 11 Desember 2026, 00.30 WIB.
select tests.set_clock('2026-12-10 17:30:00+00');

create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.v(p_k text) returns text language sql stable as $$ select v from vals where k = p_k $$;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;

-- Pemohon klinik draf dengan satu dokter (dibuat langsung; add_doctor tetap hanya untuk klinik approved).
select tests._user('ba000000-0000-4000-8000-000000000001', 'pemohon.fix1@uji.klinikku.invalid');
select tests._user('ba000000-0000-4000-8000-000000000003', 'pasien3.fix1@uji.klinikku.invalid');
update public.profiles set full_name = 'Uji Pasien Fix', phone = '081200000193', consent_at = now()
where id = 'ba000000-0000-4000-8000-000000000003';
insert into vals values ('app', 'ba000000-0000-4000-8000-000000000001'), ('p3', 'ba000000-0000-4000-8000-000000000003');
insert into public.clinics (id, owner_id, name, kind, address, district, phone, status, license_expires_on)
values ('ca000000-0000-4000-8000-000000000001', 'ba000000-0000-4000-8000-000000000001', 'Contoh Klinik Uji Draf',
  'pratama', 'Jl. Contoh Uji Draf', 'Medan Kota', '0610000077', 'draft', '2099-12-31');
insert into public.doctors (id, clinic_id, name, specialty_id, slot_minutes, status)
values ('da000000-0000-4000-8000-000000000001', 'ca000000-0000-4000-8000-000000000001', 'dr. Uji Draf',
  (select min(id) from public.specialties), 15, 'pending');

update public.doctors set verified_at = now() where id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
delete from public.doctor_sessions where doctor_id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
select d, w, '08:00'::time, '12:00'::time
from unnest(array['d0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002',
                  'd0000000-0000-4000-8000-000000000003']::uuid[]) d
cross join generate_series(1, 7) w;

-- 1. Jadwal hanya lewat save_doctor_sessions; klinik sendiri draft..approved --------------------------
select tests.login(pg_temp.id('app'), 'aal2', '{password,totp}');
select lives_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001',
  '[{"weekday":1,"start":"08:00","end":"12:00"}]')$$, 'klinik draf menyimpan jadwal dokternya lewat RPC');
reset role;
update public.clinics set status = 'needs_revision' where id = 'ca000000-0000-4000-8000-000000000001';
select tests.login(pg_temp.id('app'), 'aal2', '{password,totp}');
select lives_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001',
  '[{"weekday":1,"start":"08:00","end":"13:00"}]')$$, 'klinik perlu perbaikan menyimpan jadwal');
reset role;
update public.clinics set status = 'submitted' where id = 'ca000000-0000-4000-8000-000000000001';
select tests.login(pg_temp.id('app'), 'aal2', '{password,totp}');
select lives_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001',
  '[{"weekday":2,"start":"08:00","end":"12:00"}]')$$, 'klinik yang diajukan menyimpan jadwal');
select tests.login(pg_temp.id('app'), 'aal1', '{password}');
select throws_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001', '[]')$$,
  'P0001', 'forbidden', 'pemohon tanpa authenticator ditolak');
reset role;
update public.clinics set status = 'rejected' where id = 'ca000000-0000-4000-8000-000000000001';
select tests.login(pg_temp.id('app'), 'aal2', '{password,totp}');
select throws_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001', '[]')$$,
  'P0001', 'forbidden', 'klinik ditolak tidak menyimpan jadwal');
reset role;
update public.clinics set status = 'suspended' where id = 'ca000000-0000-4000-8000-000000000001';
select tests.login(pg_temp.id('app'), 'aal2', '{password,totp}');
select throws_ok($$select public.save_doctor_sessions('da000000-0000-4000-8000-000000000001', '[]')$$,
  'P0001', 'forbidden', 'klinik dibekukan tidak menyimpan jadwal');
reset role;
select results_eq($$select weekday::int, start_time from public.doctor_sessions
  where doctor_id = 'da000000-0000-4000-8000-000000000001'$$, $$values (2, '08:00'::time)$$,
  'jadwal terakhir yang sah tetap tersimpan');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000001', 1, '13:00', '14:00')$$, '42501', null,
  'klinik tidak bisa menyisipkan jadwal langsung');
select throws_ok($$update public.doctor_sessions set end_time = '13:00' where doctor_id = 'd0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'klinik tidak bisa mengubah jadwal langsung');
select throws_ok($$delete from public.doctor_sessions where doctor_id = 'd0000000-0000-4000-8000-000000000001'$$,
  '42501', null, 'klinik tidak bisa menghapus jadwal langsung');
select lives_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000001',
  '[{"weekday":1,"start":"08:00","end":"12:00"},{"weekday":2,"start":"08:00","end":"12:00"},
    {"weekday":3,"start":"08:00","end":"12:00"},{"weekday":4,"start":"08:00","end":"12:00"},
    {"weekday":5,"start":"08:00","end":"12:00"},{"weekday":6,"start":"08:00","end":"12:00"},
    {"weekday":7,"start":"08:00","end":"12:00"}]')$$, 'RPC tetap berjalan untuk klinik approved');

-- 5. Izin klinik diperiksa pada tanggal janji -------------------------------------------------------
reset role;
update public.clinics set license_expires_on = '2026-12-20' where id = 'c0000000-0000-4000-8000-00000000000b';
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-25')$$,
  'tanggal setelah izin klinik berakhir tidak punya slot');
select is((select count(*)::int from public.available_slots('d0000000-0000-4000-8000-000000000003', '2026-12-18')), 8,
  'tanggal sebelum izin berakhir tetap punya slot');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000003', '2026-12-25 02:00+00', null)$$,
  'P0001', 'not_bookable', 'booking setelah izin klinik berakhir ditolak');
select lives_ok($$insert into vals select 'lb', public.book('d0000000-0000-4000-8000-000000000003',
  '2026-12-18 02:00+00', null)::text$$, 'booking sebelum izin berakhir diterima');
select throws_ok($$select public.reschedule(pg_temp.id('lb'), '2026-12-25 02:00+00')$$, 'P0001', 'not_bookable',
  'ubah jadwal ke tanggal setelah izin berakhir ditolak');
reset role;
update public.clinics set license_expires_on = '2099-12-31' where id = 'c0000000-0000-4000-8000-00000000000b';

-- 2. Dokter nonaktif ---------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
insert into vals select 'ia', public.book('d0000000-0000-4000-8000-000000000002', '2026-12-11 01:00+00', 'Pusing')::text;
insert into public.health_profiles (user_id, allergies) values (auth.uid(), 'Udang');
select tests.login(tests.uid('patient_b'));
insert into vals select 'ib', public.book('d0000000-0000-4000-8000-000000000002', '2026-12-12 01:00+00', null)::text;
insert into vals select 'ic', public.book('d0000000-0000-4000-8000-000000000003', '2026-12-14 02:00+00', null)::text;
select tests.login(pg_temp.id('p3'));
insert into vals select 'pa', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-12 02:00+00', 'Flu')::text;
reset role;
insert into vals select 'ia_code', booking_code from public.appointments where id = pg_temp.id('ia');
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status, completed_at)
values ('ea000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000002', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  '2026-12-09 01:00+00', '2026-12-09 01:15+00', 'completed', '2026-12-09 02:00+00');

select tests.set_clock('2026-12-11 01:30:00+00');  -- 08.30 WIB
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is(public.check_in(pg_temp.v('ia_code')), pg_temp.id('ia'), 'pasien A check-in pada dokter A2');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select isnt_empty($$select appointment_id from public.appointment_notes$$, 'dokter aktif membaca keluhan pada janjinya');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000002', false)$$, 'klinik menonaktifkan dokter A2');
reset role;
select results_eq($$select status, cancel_reason from public.appointments
  where id in (pg_temp.id('ia'), pg_temp.id('ib')) order by starts_at$$,
  $$values ('cancelled'::text, 'Dokter tidak lagi praktik'::text), ('cancelled', 'Dokter tidak lagi praktik')$$,
  'janji checked_in dan confirmed dokter nonaktif dibatalkan');
select is((select status from public.appointments where id = 'ea000000-0000-4000-8000-000000000001'), 'completed',
  'janji yang sudah selesai tidak diubah');
select results_eq($$select current_no, waiting_nos from public.queue_states
  where doctor_id = 'd0000000-0000-4000-8000-000000000002' and queue_date = '2026-12-11'$$,
  $$values (null::int, '{}'::int[])$$, 'antrean dokter nonaktif dikosongkan');
select tests.login(tests.uid('patient_a'));
select results_eq($$select appointment_id from public.notifications$$, $$values (pg_temp.id('ia'))$$,
  'pasien A mendapat notifikasi');
select tests.login(tests.uid('patient_b'));
select results_eq($$select appointment_id from public.notifications$$, $$values (pg_temp.id('ib'))$$,
  'pasien B mendapat notifikasi');

select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'dokter nonaktif tidak membaca janji');
select is_empty($$select appointment_id from public.appointment_notes$$, 'dokter nonaktif tidak membaca keluhan');
select is_empty($$select user_id from public.health_profiles$$, 'dokter nonaktif tidak membaca profil kesehatan');
select throws_ok($$select public.call_next()$$, 'P0001', 'forbidden', 'dokter nonaktif tidak memanggil antrean');
select throws_ok($$select public.skip_patient(pg_temp.id('ia'))$$, 'P0001', 'forbidden', 'dokter nonaktif tidak melewati pasien');
select isnt_empty($$select id from public.doctors where id = 'd0000000-0000-4000-8000-000000000002'$$,
  'dokter nonaktif tetap membaca profilnya sendiri');

reset role;
update public.doctors set status = 'inactive' where id = 'd0000000-0000-4000-8000-000000000002';
select is((select count(*)::int from public.notifications where user_id = tests.uid('patient_a')), 1,
  'trigger idempoten: nonaktif ulang tidak membuat notifikasi baru');
update public.doctors set status = 'inactive' where id = 'd0000000-0000-4000-8000-000000000003';
select results_eq($$select status, cancel_reason from public.appointments where id = pg_temp.id('ic')$$,
  $$values ('cancelled'::text, 'Dokter tidak lagi praktik'::text)$$, 'jalur lain (ubah status langsung) juga membatalkan');
update public.doctors set status = 'approved' where id = 'd0000000-0000-4000-8000-000000000003';

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000002', true)$$, 'dokter A2 aktif kembali');
reset role;
select is((select count(*)::int from public.appointments where id in (pg_temp.id('ia'), pg_temp.id('ib'))
           and status = 'cancelled'), 2, 'aktif kembali tidak menghidupkan janji yang batal');
select ok(exists (select 1 from public.available_slots('d0000000-0000-4000-8000-000000000002', '2026-12-12')
                  where starts_at = '2026-12-12 01:00+00'), 'slot janji yang batal kembali kosong');

-- Dokter pending dan klinik dibekukan tidak membaca data pasien
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select id from public.appointments$$, $$values (pg_temp.id('pa'))$$, 'dokter approved membaca janjinya');
reset role;
update public.doctors set status = 'pending' where id = 'd0000000-0000-4000-8000-000000000001';
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'dokter pending tidak membaca janji');
select is_empty($$select appointment_id from public.appointment_notes$$, 'dokter pending tidak membaca keluhan');
select isnt_empty($$select id from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'$$,
  'dokter pending tetap membaca profilnya sendiri');
reset role;
update public.doctors set status = 'approved' where id = 'd0000000-0000-4000-8000-000000000001';
update public.clinics set status = 'suspended', status_reason = 'Uji' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.appointments$$, 'dokter di klinik dibekukan tidak membaca janji');
reset role;
update public.clinics set status = 'approved', status_reason = null where id = 'c0000000-0000-4000-8000-00000000000a';

-- 4. Pembatas tebakan kode pasien --------------------------------------------------------------------
select ok(not has_table_privilege('authenticated', 'public.patient_code_attempts', 'SELECT'),
  'percobaan kode tidak terbaca lewat API');
select tests.login(tests.uid('patient_a'));
insert into vals select 'good', public.create_patient_code();
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from generate_series(1, 10) n
           where public.add_walk_in('d0000000-0000-4000-8000-000000000002', 'Uji Tebak', '081200000000',
                                    'SALAH' || n) is null), 10,
  'kode pasien salah mengembalikan null tanpa membuat kunjungan');
reset role;
select is((select count(*)::int from public.patient_code_attempts where clinic_id = 'c0000000-0000-4000-8000-00000000000a'),
  10, 'setiap kode salah tercatat (tanpa raise, jadi tidak ter-rollback)');
select is((select count(*)::int from public.appointments where patient_name = 'Uji Tebak'), 0,
  'kode salah tidak membuat kunjungan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok(format($$select public.add_walk_in('d0000000-0000-4000-8000-000000000002', 'Uji Pasien A',
  '081200000000', %L)$$, pg_temp.v('good')), 'P0001', 'too_many_attempts', '10 kode salah dalam 10 menit mengunci klinik');
select lives_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000002', 'Uji Tanpa Kode', '081200000000', null)$$,
  'pasien datang langsung tanpa kode tetap bisa ditambahkan');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is(public.add_walk_in('d0000000-0000-4000-8000-000000000003', 'Uji Tebak B', '081200000000', 'SALAH99'), null,
  'klinik lain tidak ikut terkunci');
select tests.set_clock('2026-12-11 01:40:30+00');
select tests.login(tests.uid('patient_a'));
insert into vals select 'good2', public.create_patient_code();
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok(format($$insert into vals select 'wk', public.add_walk_in('d0000000-0000-4000-8000-000000000002',
  'Uji Pasien A', '081200000000', %L)::text$$, pg_temp.v('good2')), 'setelah 10 menit klinik bisa memakai kode lagi');
reset role;
select is((select patient_id from public.appointments where id = pg_temp.id('wk')), tests.uid('patient_a'),
  'kode sah menautkan kunjungan');

-- 6. Riwayat janji tidak ikut terhapus --------------------------------------------------------------
select is((select string_agg(conname::text || '=' || confdeltype::text, ',' order by conname::text) from pg_constraint
  where conname in ('appointments_clinic_id_fkey', 'appointments_doctor_id_fkey', 'appointment_notes_appointment_id_fkey')),
  'appointment_notes_appointment_id_fkey=r,appointments_clinic_id_fkey=r,appointments_doctor_id_fkey=r',
  'relasi janji memakai on delete restrict');
select throws_ok($$delete from public.doctors where id = 'd0000000-0000-4000-8000-000000000002'$$, '23503', null,
  'dokter yang punya riwayat janji tidak bisa dihapus');
select throws_ok($$delete from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$, '23503', null,
  'klinik yang punya riwayat janji tidak bisa dihapus');
select throws_ok($$delete from public.appointments where id = pg_temp.id('pa')$$, '23503', null,
  'janji yang punya catatan keluhan tidak bisa dihapus');

select * from finish();
rollback;
