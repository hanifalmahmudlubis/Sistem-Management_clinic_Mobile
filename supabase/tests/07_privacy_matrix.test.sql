-- Matriks privasi spec §5 untuk rekam medis (medical_records, record_addenda) dan data kesehatan, plus
-- submit_record/add_addendum. Satu asersi per sel matriks rekam medis.
begin;
select plan(103);

-- Jumat 11 Desember 2026, 00.30 WIB.
select tests.set_clock('2026-12-10 17:30:00+00');

create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.v(p_k text) returns text language sql stable as $$ select v from vals where k = p_k $$;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;
-- Isi rekam medis yang sah.
create function pg_temp.soap() returns jsonb language sql immutable as $$
  select '{"subjective":"Demam dua hari","objective":"Suhu 38,5 C","assessment":"Demam virus",
    "plan":"Istirahat di rumah","patient_note":"Minum air yang banyak",
    "prescriptions":[{"name":" Parasetamol 500 mg ","dose":"3 x 1","instructions":"Sesudah makan"}]}'::jsonb
$$;
grant execute on function pg_temp.v(text), pg_temp.id(text), pg_temp.soap() to anon, authenticated;

update public.doctors set verified_at = now() where id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
delete from public.doctor_sessions where doctor_id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
select d, w, '08:00'::time, '12:00'::time
from unnest(array['d0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002',
                  'd0000000-0000-4000-8000-000000000003']::uuid[]) d
cross join generate_series(1, 7) w;

-- Struktur: tidak ada hak tulis API, tamu tanpa hak baca ----------------------------------------------
select is_empty(
  $$select t || ':' || r || ':' || p from unnest(array['public.medical_records', 'public.record_addenda']) t
    cross join unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) p
    where has_table_privilege(r, t, p)$$,
  'tidak ada peran API yang bisa menulis, mengubah, atau menghapus rekam medis dan catatan tambahan');
select is_empty(
  $$select p.proname::text from pg_proc p
    where p.pronamespace = 'public'::regnamespace
      and (p.prosrc ilike '%medical_records%' or p.prosrc ilike '%record_addenda%')
      and p.proname not in ('submit_record', 'add_addendum',
                            -- Hanya memeriksa apakah akun pernah menjadi penulis (exists); tidak mengembalikan isi.
                            'delete_my_account')$$,
  'tidak ada fungsi public lain yang menyentuh rekam medis (tidak ada jalur baca untuk klinik)');

-- Janji: pasien A dan B pada dokter A, dengan profil kesehatan ---------------------------------------
select tests.login(tests.uid('patient_a'));
insert into vals select 'ap', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-11 01:00+00', 'Demam')::text;
insert into public.health_profiles (user_id, allergies) values (auth.uid(), 'Udang');
select tests.login(tests.uid('patient_b'));
insert into vals select 'bp', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-11 01:15+00', 'Batuk')::text;
insert into public.health_profiles (user_id, allergies) values (auth.uid(), 'Debu');
reset role;
insert into vals select 'ap_code', booking_code from public.appointments where id = pg_temp.id('ap');
insert into vals select 'bp_code', booking_code from public.appointments where id = pg_temp.id('bp');

-- Keluhan dan profil kesehatan (sel matriks baris "Keluhan, tanggal lahir, jenis kelamin, alergi")
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select isnt_empty($$select 1 from public.appointment_notes where appointment_id = pg_temp.id('ap')$$,
  'dokter membaca keluhan sejak janji dibuat');
select isnt_empty($$select 1 from public.health_profiles where user_id = tests.uid('patient_a')$$,
  'dokter membaca profil kesehatan pasien pada janjinya sejak janji dibuat');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select 1 from public.appointment_notes$$, 'klinik membaca nol baris keluhan');
select is_empty($$select 1 from public.health_profiles$$, 'klinik membaca nol baris profil kesehatan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select 1 from public.appointment_notes$$, 'admin membaca nol baris keluhan');
select is_empty($$select 1 from public.health_profiles$$, 'admin membaca nol baris profil kesehatan');

-- Check-in dan panggil -------------------------------------------------------------------------------
select tests.set_clock('2026-12-11 01:30:00+00');  -- 08.30 WIB
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select public.check_in(pg_temp.v('ap_code'));
select public.check_in(pg_temp.v('bp_code'));
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is(public.call_next(), pg_temp.id('ap'), 'dokter A memanggil pasien A');

-- submit_record: siapa yang boleh ---------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'forbidden',
  'klinik tidak bisa menulis rekam medis');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'forbidden',
  'pasien tidak bisa menulis rekam medis');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'forbidden',
  'admin tidak bisa menulis rekam medis');
select tests.login(tests.uid('doctor_a'), 'aal1', '{password}');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'forbidden',
  'dokter penulis tanpa authenticator tidak bisa menulis');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'not_found',
  'dokter lain di klinik yang sama tidak bisa menulis untuk pasien dokter A');
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'not_found',
  'dokter klinik lain tidak bisa menulis untuk pasien dokter A');

-- submit_record: isi ---------------------------------------------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_record(pg_temp.id('bp'), pg_temp.soap())$$, 'P0001', 'invalid_transition',
  'janji yang belum diperiksa (checked_in) ditolak');
select throws_ok($$select public.submit_record(gen_random_uuid(), pg_temp.soap())$$, 'P0001', 'not_found',
  'janji yang tidak ada ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap() - 'assessment')$$, 'P0001',
  'assessment_required', 'diagnosis tidak ada ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap() || '{"assessment":"   "}')$$, 'P0001',
  'assessment_required', 'diagnosis kosong ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap() || '{"diagnosis_code":"A01"}')$$,
  'P0001', 'invalid_payload', 'kunci di luar daftar ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap() || '{"plan":12}')$$,
  'P0001', 'invalid_payload', 'isian bukan teks ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'),
  pg_temp.soap() || jsonb_build_object('subjective', repeat('a', 4001)))$$,
  'P0001', 'invalid_payload', 'isian lebih dari 4000 karakter ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap() || jsonb_build_object('prescriptions',
  (select jsonb_agg(jsonb_build_object('name', 'Obat ' || n)) from generate_series(1, 31) n)))$$,
  'P0001', 'invalid_payload', 'lebih dari 30 baris resep ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'),
  pg_temp.soap() || '{"prescriptions":[{"dose":"3 x 1"}]}')$$,
  'P0001', 'invalid_payload', 'resep tanpa nama obat ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'),
  pg_temp.soap() || '{"prescriptions":[{"name":"Obat","harga":1000}]}')$$,
  'P0001', 'invalid_payload', 'kunci resep di luar daftar ditolak');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), '"Demam virus"')$$,
  'P0001', 'invalid_payload', 'isi bukan objek ditolak');

select lives_ok($$insert into vals select 'rec', public.submit_record(pg_temp.id('ap'), pg_temp.soap())::text$$,
  'dokter penulis mengirim rekam medis');
select throws_ok($$select public.submit_record(pg_temp.id('ap'), pg_temp.soap())$$, 'P0001', 'already_completed',
  'kirim kedua kali ditolak');
reset role;
select results_eq($$select status, completed_at from public.appointments where id = pg_temp.id('ap')$$,
  $$values ('completed'::text, '2026-12-11 01:30:00+00'::timestamptz)$$,
  'janji selesai dalam transaksi yang sama, jam server');
select results_eq($$select current_no, waiting_nos from public.queue_states
  where doctor_id = 'd0000000-0000-4000-8000-000000000001' and queue_date = '2026-12-11'$$,
  $$values (null::int, '{2}'::int[])$$, 'antrean diperbarui: tidak ada yang diperiksa, nomor 2 menunggu');
select is((select count(*)::int from public.medical_records where appointment_id = pg_temp.id('ap')), 1,
  'tepat satu rekam medis per janji');
select results_eq(
  $$select appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, assessment, prescriptions
    from public.medical_records where id = pg_temp.id('rec')$$,
  $$values (pg_temp.id('ap'), tests.uid('doctor_a'), tests.uid('patient_a'), 'Uji patient_a'::text,
            'dr. Uji Andalas'::text, 'Contoh Klinik Uji Alfa'::text, 'Demam virus'::text,
            '[{"name":"Parasetamol 500 mg","dose":"3 x 1","instructions":"Sesudah makan"}]'::jsonb)$$,
  'rekam medis menyimpan salinan nama pasien, dokter, klinik, dan resep yang dirapikan');
select throws_ok($$update public.medical_records set assessment = 'Ubah' where id = pg_temp.id('rec')$$,
  'P0001', 'forbidden', 'rekam medis tidak bisa diubah, bahkan oleh pemilik database');
select throws_ok($$delete from public.medical_records where id = pg_temp.id('rec')$$,
  'P0001', 'forbidden', 'rekam medis tidak bisa dihapus, bahkan oleh pemilik database');

-- add_addendum ---------------------------------------------------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'add', public.add_addendum(pg_temp.id('rec'), 'Koreksi: dosis 2 x 1')::text$$,
  'penulis menambah catatan koreksi');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), '   ')$$, 'P0001', 'invalid_payload',
  'catatan kosong ditolak');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), repeat('a', 4001))$$, 'P0001', 'invalid_payload',
  'catatan lebih dari 4000 karakter ditolak');
select tests.login(tests.uid('doctor_a'), 'aal1', '{password}');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Koreksi lagi')$$, 'P0001', 'forbidden',
  'penulis tanpa authenticator tidak bisa menambah catatan');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Bukan penulis')$$, 'P0001', 'not_found',
  'dokter lain di klinik yang sama tidak bisa menambah catatan');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Pasien')$$, 'P0001', 'forbidden',
  'pasien tidak bisa menambah catatan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Klinik')$$, 'P0001', 'forbidden',
  'klinik tidak bisa menambah catatan');
reset role;
select throws_ok($$update public.record_addenda set body = 'Ubah' where id = pg_temp.id('add')$$,
  'P0001', 'forbidden', 'catatan tambahan tidak bisa diubah');

-- Matriks rekam medis: satu asersi per sel ------------------------------------------------------------
select tests.anon();
select throws_ok($$select id from public.medical_records$$, '42501', null, 'tamu: rekam medis ditolak');
select throws_ok($$select id from public.record_addenda$$, '42501', null, 'tamu: catatan tambahan ditolak');
reset role;
select tests.login(tests.uid('patient_a'));
select results_eq($$select id from public.medical_records$$, $$values (pg_temp.id('rec'))$$,
  'pasien ybs.: membaca rekam medisnya');
select results_eq($$select id from public.record_addenda$$, $$values (pg_temp.id('add'))$$,
  'pasien ybs.: membaca catatan tambahan rekam medisnya');
select tests.login(tests.uid('patient_b'));
select is_empty($$select id from public.medical_records$$, 'pasien lain: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'pasien lain: nol baris catatan tambahan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'klinik ybs. (approved): nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'klinik ybs. (approved): nol baris catatan tambahan');
select isnt_empty($$select id from public.appointments where id = pg_temp.id('ap')$$,
  'klinik ybs. tetap membaca janjinya (pembanding untuk sematan di bawah)');
select is((select count(r.id)::int from public.appointments a join public.medical_records r on r.appointment_id = a.id),
  0, 'klinik ybs.: sematan appointments -> medical_records kosong');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'klinik lain: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'klinik lain: nol baris catatan tambahan');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select id from public.medical_records$$, $$values (pg_temp.id('rec'))$$,
  'dokter penulis: membaca rekam medis tulisannya');
select results_eq($$select id from public.record_addenda$$, $$values (pg_temp.id('add'))$$,
  'dokter penulis: membaca catatan tambahannya');
select tests.login(tests.uid('doctor_a'), 'aal1', '{password}');
select is_empty($$select id from public.medical_records$$, 'dokter penulis sesi aal1: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'dokter penulis sesi aal1: nol baris catatan tambahan');
select tests.login(tests.uid('doctor_a'), 'aal2', '{otp,totp}');
select is_empty($$select id from public.medical_records$$, 'dokter penulis tanpa password (amr salah): nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'dokter penulis tanpa password (amr salah): nol baris catatan');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'dokter lain di klinik yang sama: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'dokter lain di klinik yang sama: nol baris catatan tambahan');
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'dokter klinik lain: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'dokter klinik lain: nol baris catatan tambahan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'admin: nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'admin: nol baris catatan tambahan');

-- Tulis/ubah/hapus langsung ditolak untuk setiap peran -----------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$insert into public.medical_records (appointment_id, author_id, patient_name, doctor_name, clinic_name,
  assessment) values (pg_temp.id('bp'), auth.uid(), 'x', 'x', 'x', 'x')$$, '42501', null,
  'dokter tidak bisa menyisipkan rekam medis langsung');
select throws_ok($$update public.medical_records set assessment = 'Ubah'$$, '42501', null, 'dokter penulis: ubah ditolak');
select throws_ok($$delete from public.medical_records$$, '42501', null, 'dokter penulis: hapus ditolak');
select throws_ok($$update public.record_addenda set body = 'Ubah'$$, '42501', null, 'dokter penulis: ubah catatan ditolak');
select throws_ok($$delete from public.record_addenda$$, '42501', null, 'dokter penulis: hapus catatan ditolak');
select tests.login(tests.uid('patient_a'));
select throws_ok($$update public.medical_records set assessment = 'Ubah'$$, '42501', null, 'pasien ybs.: ubah ditolak');
select throws_ok($$delete from public.medical_records$$, '42501', null, 'pasien ybs.: hapus ditolak');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$update public.medical_records set assessment = 'Ubah'$$, '42501', null, 'klinik: ubah ditolak');
select throws_ok($$delete from public.medical_records$$, '42501', null, 'klinik: hapus ditolak');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$update public.medical_records set assessment = 'Ubah'$$, '42501', null, 'admin: ubah ditolak');
select throws_ok($$delete from public.medical_records$$, '42501', null, 'admin: hapus ditolak');
select tests.anon();
select throws_ok($$delete from public.medical_records$$, '42501', null, 'tamu: hapus ditolak');
reset role;

-- Batal menutup akses dokter ke keluhan dan profil kesehatan ------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select public.clinic_cancel(pg_temp.id('bp'), 'Pasien pulang');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is_empty($$select 1 from public.appointment_notes where appointment_id = pg_temp.id('bp')$$,
  'dokter tidak membaca keluhan setelah janji batal');
select is_empty($$select 1 from public.health_profiles where user_id = tests.uid('patient_b')$$,
  'dokter tidak membaca profil kesehatan setelah janji batal');

-- Kunjungan langsung tanpa akun: hanya penulis yang membaca --------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
insert into vals select 'wk', public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Tanpa Akun',
  '081200000077', null)::text;
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is(public.call_next(), pg_temp.id('wk'), 'dokter memanggil pasien datang langsung');
select lives_ok($$insert into vals select 'rec_wk', public.submit_record(pg_temp.id('wk'),
  '{"assessment":"Faringitis"}')::text$$, 'rekam medis kunjungan tanpa akun terkirim');
select set_eq($$select id from public.medical_records$$, $$values (pg_temp.id('rec')), (pg_temp.id('rec_wk'))$$,
  'penulis membaca rekam medis kunjungan tanpa akun');
reset role;
select is((select patient_id from public.medical_records where id = pg_temp.id('rec_wk')), null,
  'rekam medis kunjungan tanpa akun tidak tertaut ke akun mana pun');
select tests.login(tests.uid('patient_a'));
select is_empty($$select id from public.medical_records where id = pg_temp.id('rec_wk')$$,
  'pasien lain tidak membaca rekam medis kunjungan tanpa akun');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records where id = pg_temp.id('rec_wk')$$,
  'klinik tidak membaca rekam medis kunjungan tanpa akun');

-- Jendela 24 jam data kesehatan; rekam medis tidak terikat jendela ------------------------------------
select tests.set_clock('2026-12-12 00:30:00+00');  -- 23 jam setelah selesai
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select isnt_empty($$select 1 from public.appointment_notes where appointment_id = pg_temp.id('ap')$$,
  'dokter masih membaca keluhan 23 jam setelah selesai');
select isnt_empty($$select 1 from public.health_profiles where user_id = tests.uid('patient_a')$$,
  'dokter masih membaca profil kesehatan 23 jam setelah selesai');
select tests.set_clock('2026-12-12 02:30:00+00');  -- 25 jam setelah selesai
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is_empty($$select 1 from public.appointment_notes where appointment_id = pg_temp.id('ap')$$,
  'dokter tidak membaca keluhan 25 jam setelah selesai');
select is_empty($$select 1 from public.health_profiles where user_id = tests.uid('patient_a')$$,
  'dokter tidak membaca profil kesehatan 25 jam setelah selesai');
select is((select count(*)::int from public.medical_records), 2,
  'penulis tetap membaca rekam medisnya setelah jendela 24 jam');
select tests.login(tests.uid('patient_a'));
select results_eq($$select id from public.medical_records$$, $$values (pg_temp.id('rec'))$$,
  'pasien tetap membaca rekam medisnya kapan pun');

-- Dokter nonaktif: tetap membaca miliknya, tidak menulis baru -----------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', false);
reset role;
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, queue_no, queue_date, queue_pos)
values ('eb000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  '2026-12-12 02:30+00', '2026-12-12 02:45+00', true, 'in_progress', 1, '2026-12-12', 1);
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 2, 'dokter nonaktif tetap membaca rekam medis tulisannya');
select is((select count(*)::int from public.record_addenda), 1, 'dokter nonaktif tetap membaca catatan tambahannya');
select throws_ok($$select public.submit_record('eb000000-0000-4000-8000-000000000001', pg_temp.soap())$$,
  'P0001', 'forbidden', 'dokter nonaktif tidak bisa menulis rekam medis baru');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Koreksi setelah nonaktif')$$,
  'P0001', 'forbidden', 'dokter nonaktif tidak bisa menambah catatan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', true);

-- Klinik dibekukan: dokter tetap membaca miliknya, tidak menulis; klinik nol baris; pasien tetap membaca --
reset role;
update public.clinics set status = 'suspended', status_reason = 'Uji' where id = 'c0000000-0000-4000-8000-00000000000a';
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, queue_no, queue_date, queue_pos)
values ('eb000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  '2026-12-12 03:00+00', '2026-12-12 03:15+00', true, 'in_progress', 2, '2026-12-12', 2);
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 2, 'dokter di klinik beku tetap membaca rekam medisnya');
select throws_ok($$select public.submit_record('eb000000-0000-4000-8000-000000000002', pg_temp.soap())$$,
  'P0001', 'forbidden', 'dokter di klinik beku tidak bisa menulis rekam medis baru');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Koreksi saat beku')$$,
  'P0001', 'forbidden', 'dokter di klinik beku tidak bisa menambah catatan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.medical_records$$, 'klinik ybs. (dibekukan): nol baris rekam medis');
select is_empty($$select id from public.record_addenda$$, 'klinik ybs. (dibekukan): nol baris catatan tambahan');
select tests.login(tests.uid('patient_a'));
select results_eq($$select id from public.medical_records$$, $$values (pg_temp.id('rec'))$$,
  'pasien tetap membaca rekam medis walau klinik dibekukan');

-- Batas catatan tambahan (ukuran database paket gratis) ------------------------------------------------
reset role;
update public.clinics set status = 'approved', status_reason = null where id = 'c0000000-0000-4000-8000-00000000000a';
insert into public.record_addenda (record_id, author_id, body)
select pg_temp.id('rec'), tests.uid('doctor_a'), 'Catatan uji ' || n from generate_series(1, 19) n;
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_addendum(pg_temp.id('rec'), 'Catatan ke-21')$$, 'P0001', 'addendum_limit',
  'maksimal 20 catatan tambahan per rekam medis');

select * from finish();
rollback;
