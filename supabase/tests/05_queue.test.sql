begin;
select plan(87);

-- Jumat 11 Desember 2026, 00.30 WIB.
select tests.set_clock('2026-12-10 17:30:00+00');

-- Persiapan ------------------------------------------------------------------------------------------
create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.v(p_k text) returns text language sql stable as $$ select v from vals where k = p_k $$;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;

select tests._user('b9000000-0000-4000-8000-000000000003', 'pasien3.antrean@uji.klinikku.invalid');
select tests._user('b9000000-0000-4000-8000-000000000004', 'pasien4.antrean@uji.klinikku.invalid');
select tests._user('b9000000-0000-4000-8000-000000000005', 'pasien5.antrean@uji.klinikku.invalid');
update public.profiles p set full_name = 'Uji Antrean ' || right(p.id::text, 1), phone = '0812000009' || right(p.id::text, 2),
  consent_at = now()
where p.id in ('b9000000-0000-4000-8000-000000000003', 'b9000000-0000-4000-8000-000000000004',
               'b9000000-0000-4000-8000-000000000005');
insert into vals values ('p3', 'b9000000-0000-4000-8000-000000000003'), ('p4', 'b9000000-0000-4000-8000-000000000004'),
  ('p5', 'b9000000-0000-4000-8000-000000000005');

delete from public.doctor_sessions where doctor_id in (
  'd0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002', 'd0000000-0000-4000-8000-000000000003');
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
select d, w, '08:00'::time, '12:00'::time
from unnest(array['d0000000-0000-4000-8000-000000000001', 'd0000000-0000-4000-8000-000000000002',
                  'd0000000-0000-4000-8000-000000000003']::uuid[]) d
cross join generate_series(1, 7) w;

-- Janji (Jumat 11 Desember kecuali disebut lain)
select tests.login(tests.uid('patient_a'));
insert into vals select 'qa', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-11 01:00+00', 'Batuk')::text;
select tests.login(tests.uid('patient_b'));
insert into vals select 'qb', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-11 01:15+00', null)::text;
select tests.login(pg_temp.id('p3'));
insert into vals select 'qc', public.book('d0000000-0000-4000-8000-000000000002', '2026-12-11 03:00+00', null)::text;
select tests.login(pg_temp.id('p4'));
insert into vals select 'qd', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-11 02:00+00', null)::text;
insert into vals select 'qf', public.book('d0000000-0000-4000-8000-000000000002', '2026-12-14 01:00+00', null)::text;
select tests.login(pg_temp.id('p5'));
insert into vals select 'qe', public.book('d0000000-0000-4000-8000-000000000001', '2026-12-12 01:00+00', null)::text;
reset role;
insert into vals select k || '_code', a.booking_code from public.appointments a join vals on a.id = vals.v::uuid
where vals.k in ('qa', 'qb', 'qe');
select is((select count(*)::int from vals where k like 'q%'), 9, 'enam janji dan tiga kode booking siap');

select tests.set_clock('2026-12-11 01:30:00+00');  -- 08.30 WIB

-- check_in -------------------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qa_code')), 'P0001', 'not_found',
  'klinik lain tidak bisa check-in kode klinik A');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qe_code')), 'P0001', 'not_today',
  'check-in hanya pada hari janji');
select throws_ok($$select public.check_in('ZZZZZZ')$$, 'P0001', 'not_found', 'kode tak dikenal ditolak');
select is(public.check_in(lower(pg_temp.v('qa_code'))), pg_temp.id('qa'), 'check-in dengan huruf kecil diterima');
select results_eq($$select status, queue_no, queue_date from public.appointments where id = pg_temp.id('qa')$$,
  $$values ('checked_in'::text, 1, '2026-12-11'::date)$$, 'nomor antrean mulai 1 per dokter per hari');
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qa_code')), 'P0001', 'invalid_transition',
  'kode yang sudah check-in tidak bisa dipakai lagi');
select is(public.check_in(pg_temp.v('qb_code')), pg_temp.id('qb'), 'check-in pasien kedua');
select is((select queue_no from public.appointments where id = pg_temp.id('qb')), 2, 'nomor kedua');
select lives_ok($$insert into vals select 'w2', public.add_walk_in('d0000000-0000-4000-8000-000000000002',
  'Uji Datang Langsung', '0812-9999-9999', null)::text$$, 'pasien datang langsung untuk dokter A2');
select results_eq($$select queue_no, status, is_walk_in, patient_id is null, patient_phone, booking_code is null
  from public.appointments where id = pg_temp.id('w2')$$,
  $$values (1, 'checked_in'::text, true, true, '081299999999'::text, true)$$,
  'dokter lain punya nomor antrean sendiri mulai 1');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qb_code')), 'P0001', 'forbidden', 'dokter tidak melakukan check-in');
select tests.login(tests.uid('patient_a'));
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qa_code')), 'P0001', 'forbidden', 'pasien tidak melakukan check-in');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select throws_ok(format('select public.check_in(%L)', pg_temp.v('qb_code')), 'P0001', 'forbidden',
  'klinik tanpa authenticator tidak melakukan check-in');

-- queue_states ---------------------------------------------------------------------------------------
reset role;
select is_empty($$select column_name from information_schema.columns
  where table_schema = 'public' and table_name = 'queue_states'
    and (column_name ~ '(patient|name|phone|user)' or column_name = 'id')$$,
  'queue_states tidak memuat nama, telepon, atau id pasien');
select set_eq($$select column_name::text from information_schema.columns where table_schema = 'public' and table_name = 'queue_states'$$,
  $$values ('doctor_id'), ('queue_date'), ('current_no'), ('waiting_nos')$$, 'kolom queue_states hanya nomor');
select tests.login(tests.uid('patient_a'));
select results_eq($$select current_no, waiting_nos from public.queue_states
  where doctor_id = 'd0000000-0000-4000-8000-000000000001' and queue_date = '2026-12-11'$$,
  $$values (null::int, array[1, 2])$$, 'pasien melihat antrean dokternya hari ini');
select is((select count(*)::int from public.queue_states), 1, 'pasien hanya melihat antrean dokter janjinya');
select tests.login(pg_temp.id('p5'));
select is_empty($$select * from public.queue_states$$, 'pasien tanpa janji hari itu tidak melihat antrean');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.queue_states), 2, 'klinik melihat antrean semua dokternya');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select * from public.queue_states$$, 'klinik lain tidak melihat antrean klinik A');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select doctor_id from public.queue_states$$, $$values ('d0000000-0000-4000-8000-000000000001'::uuid)$$,
  'dokter melihat antreannya saja');
select tests.anon();
select throws_ok($$select * from public.queue_states$$, '42501', null, 'tamu tidak melihat antrean');
reset role;

-- call_next dan skip_patient ------------------------------------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is(public.call_next(), pg_temp.id('qa'), 'dokter memanggil nomor terkecil');
select results_eq($$select status from public.appointments where id = pg_temp.id('qa')$$, $$values ('in_progress'::text)$$,
  'pasien terpanggil sedang diperiksa');
select results_eq($$select current_no, waiting_nos from public.queue_states where queue_date = '2026-12-11'$$,
  $$values (1, array[2])$$, 'antrean: nomor 1 diperiksa, nomor 2 menunggu');
select throws_ok($$select public.call_next()$$, 'P0001', 'still_in_progress', 'tidak bisa memanggil saat masih ada yang diperiksa');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select throws_ok($$select public.skip_patient(pg_temp.id('qa'))$$, 'P0001', 'not_found', 'dokter lain tidak bisa melewati pasien');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.call_next()$$, 'P0001', 'forbidden', 'klinik tidak memanggil antrean dokter');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.skip_patient(pg_temp.id('qa'))$$, 'dokter melewati pasien yang tidak ada di tempat');
select results_eq($$select status, queue_no from public.appointments where id = pg_temp.id('qa')$$,
  $$values ('checked_in'::text, 1)$$, 'pasien yang dilewati kembali menunggu tanpa ganti nomor');
select results_eq($$select current_no, waiting_nos from public.queue_states where queue_date = '2026-12-11'$$,
  $$values (null::int, array[2, 1])$$, 'pasien yang dilewati pindah ke akhir giliran');
select is(public.call_next(), pg_temp.id('qb'), 'panggilan berikutnya mengambil giliran terdepan');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'w3', public.add_walk_in('d0000000-0000-4000-8000-000000000001',
  'Uji patient_a', '081200000000', null)::text$$, 'datang langsung dengan nama dan telepon sama dengan akun pasien A');
select results_eq($$select patient_id is null, queue_no from public.appointments where id = pg_temp.id('w3')$$,
  $$values (true, 3)$$, 'tanpa kode pasien, kunjungan tidak tertaut ke akun walau nama dan telepon sama');
select tests.login(tests.uid('patient_a'));
select ok(pg_temp.id('w3') not in (select id from public.appointments), 'pasien A tidak melihat kunjungan yang tidak tertaut');
reset role;
update public.appointments set status = 'completed', completed_at = private.clock() where id = pg_temp.id('qb');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select current_no, waiting_nos from public.queue_states where queue_date = '2026-12-11'$$,
  $$values (null::int, array[1, 3])$$, 'antrean diperbarui saat kunjungan selesai');
select is(public.call_next(), pg_temp.id('qa'), 'pasien yang dilewati dipanggil sesuai gilirannya');

-- Kode pasien ----------------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select lives_ok($$insert into vals select 'code1', public.create_patient_code()$$, 'pasien membuat kode pasien');
select matches(pg_temp.v('code1'), '^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{8}$', 'kode pasien 8 karakter');
select throws_ok($$select * from public.patient_codes$$, '42501', null, 'pasien tidak membaca tabel kode');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_patient_code()$$, 'P0001', 'forbidden', 'akun klinik tidak membuat kode pasien');
select lives_ok($$insert into vals select 'w4', public.add_walk_in('d0000000-0000-4000-8000-000000000001',
  'Uji Pasien A', '081200000000', pg_temp.v('code1'))::text$$, 'datang langsung dengan kode pasien');
select results_eq($$select patient_id, queue_no from public.appointments where id = pg_temp.id('w4')$$,
  $$values (tests.uid('patient_a'), 4)$$, 'kode pasien menautkan kunjungan ke akunnya');
select is(public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Pasien A', '081200000000',
  pg_temp.v('code1')), null, 'kode pasien yang sudah dipakai ditolak (null, percobaan dicatat)');
select tests.login(tests.uid('patient_a'));
select ok(pg_temp.id('w4') in (select id from public.appointments), 'pasien melihat kunjungan yang tertaut');
select lives_ok($$insert into vals select 'code2', public.create_patient_code()$$, 'pasien membuat kode baru');
select tests.set_clock('2026-12-11 01:40:01+00');  -- 10 menit 1 detik kemudian
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is(public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Pasien A', '081200000000',
  pg_temp.v('code2')), null, 'kode pasien lewat 10 menit ditolak');
select is(public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Pasien A', '081200000000',
  'SALAH123'), null, 'kode pasien salah ditolak');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'x', '081200000000', null)$$,
  'P0001', 'invalid_name', 'nama pasien datang langsung wajib');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Pasien', '12', null)$$,
  'P0001', 'invalid_phone', 'telepon pasien datang langsung wajib sah');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji Pasien', '081200000000', null)$$,
  'P0001', 'forbidden', 'klinik lain tidak menambah pasien ke dokter klinik A');
select tests.set_clock('2026-12-11 01:30:00+00');

-- Tidak hadir ----------------------------------------------------------------------------------------
select tests.set_clock('2026-12-11 03:29:00+00');  -- menit ke-29 setelah 10.00 WIB
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.mark_no_show(pg_temp.id('qc'))$$, 'P0001', 'too_early', 'tidak hadir belum bisa pada menit ke-29');
select tests.set_clock('2026-12-11 03:30:00+00');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.mark_no_show(pg_temp.id('qc'))$$, 'P0001', 'not_found', 'klinik lain tidak menandai tidak hadir');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.mark_no_show(pg_temp.id('qc'))$$, 'tidak hadir bisa pada menit ke-30');
select is((select status from public.appointments where id = pg_temp.id('qc')), 'no_show', 'status tidak hadir');
select throws_ok($$select public.mark_no_show(pg_temp.id('w2'))$$, 'P0001', 'invalid_transition',
  'pasien yang sudah check-in tidak ditandai tidak hadir');

-- Pembatalan oleh klinik -----------------------------------------------------------------------------
select throws_ok($$select public.clinic_cancel(pg_temp.id('qd'), '  ')$$, 'P0001', 'reason_required', 'alasan wajib');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.clinic_cancel(pg_temp.id('qd'), 'Uji')$$, 'P0001', 'not_found',
  'klinik lain tidak membatalkan janji klinik A');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.clinic_cancel(pg_temp.id('qd'), 'Dokter berhalangan')$$, 'klinik membatalkan janji');
select results_eq($$select status, cancel_reason from public.appointments where id = pg_temp.id('qd')$$,
  $$values ('cancelled'::text, 'Dokter berhalangan'::text)$$, 'janji batal dengan alasan klinik');
select throws_ok($$select public.clinic_cancel(pg_temp.id('qa'), 'Uji')$$, 'P0001', 'invalid_transition',
  'pasien yang sedang diperiksa tidak dibatalkan');
select tests.login(pg_temp.id('p4'));
select results_eq($$select appointment_id from public.notifications$$, $$values (pg_temp.id('qd'))$$,
  'pasien mendapat notifikasi pembatalan klinik');

-- Cuti dokter ----------------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select id, patient_name from public.time_off_conflicts('d0000000-0000-4000-8000-000000000002',
  '2026-12-14', '2026-12-15')$$, $$values (pg_temp.id('qf'), 'Uji Antrean 4'::text)$$, 'klinik melihat janji yang bentrok');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000002', '2026-12-14', '2026-12-15',
  'Seminar', false)$$, 'P0001', 'has_conflicts', 'cuti dengan janji bentrok perlu konfirmasi');
select is_empty($$select id from public.doctor_time_off where doctor_id = 'd0000000-0000-4000-8000-000000000002'$$,
  'cuti belum tersimpan tanpa konfirmasi');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000002', '2026-12-15', '2026-12-14',
  null, true)$$, 'P0001', 'invalid_date', 'tanggal akhir sebelum tanggal awal ditolak');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000002', '2026-12-10', '2026-12-10',
  null, true)$$, 'P0001', 'invalid_date', 'cuti untuk hari yang sudah lewat ditolak');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000002', '2026-12-14', '2026-12-15',
  null, true)$$, 'P0001', 'forbidden', 'klinik lain tidak mengatur cuti dokter klinik A');
select throws_ok($$select * from public.time_off_conflicts('d0000000-0000-4000-8000-000000000002', '2026-12-14', '2026-12-15')$$,
  'P0001', 'forbidden', 'klinik lain tidak melihat janji yang bentrok');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000002', '2026-12-14', '2026-12-15',
  'Seminar', true)$$, 'cuti dengan konfirmasi membatalkan janji yang bentrok');
select results_eq($$select status, cancel_reason from public.appointments where id = pg_temp.id('qf')$$,
  $$values ('cancelled'::text, 'Dokter cuti'::text)$$, 'janji batal dengan alasan dokter cuti');
select isnt_empty($$select id from public.doctor_time_off where doctor_id = 'd0000000-0000-4000-8000-000000000002'$$,
  'klinik membaca cuti dokternya');
select is_empty($$select * from public.available_slots('d0000000-0000-4000-8000-000000000002', '2026-12-14')$$,
  'hari cuti tidak punya slot');
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select isnt_empty($$select id from public.doctor_time_off$$, 'dokter membaca cutinya');
select tests.login(tests.uid('patient_a'));
select is_empty($$select id from public.doctor_time_off$$, 'pasien tidak membaca catatan cuti');
select tests.login(pg_temp.id('p4'));
select is((select count(*)::int from public.notifications), 2, 'pasien mendapat notifikasi cuti');

-- Pembersihan malam ----------------------------------------------------------------------------------
reset role;
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at, status)
values ('e9000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000b',
  'd0000000-0000-4000-8000-000000000003', 'b9000000-0000-4000-8000-000000000005', 'Uji Antrean 5', '081200000905',
  '2026-12-11 04:00+00', '2026-12-11 04:30+00', 'confirmed');
select tests.set_clock('2026-12-11 18:00:00+00');  -- Sabtu 12 Desember 01.00 WIB
select lives_ok($$select private.nightly_cleanup()$$, 'pembersihan malam berjalan');
select is((select status from public.appointments where id = 'e9000000-0000-4000-8000-000000000001'), 'no_show',
  'janji kemarin yang tidak check-in menjadi tidak hadir');
select results_eq($$select status, cancel_reason from public.appointments where id = pg_temp.id('w3')$$,
  $$values ('cancelled'::text, 'Kunjungan tidak diselesaikan'::text)$$, 'yang sudah check-in tetapi tidak diperiksa dibatalkan');
select is((select status from public.appointments where id = pg_temp.id('qa')), 'in_progress',
  'yang sedang diperiksa dibiarkan agar dokter bisa mengirim rekam medis');
select is((select status from public.appointments where id = pg_temp.id('qe')), 'confirmed', 'janji hari ini tidak disentuh');
select is_empty($$select * from public.queue_states where queue_date < '2026-12-12'$$, 'antrean hari lalu dihapus');
select is((select schedule from cron.job where jobname = 'klinikku-nightly-cleanup'), '0 18 * * *',
  'pg_cron menjalankan pembersihan pukul 01.00 WIB (18.00 UTC)');
select set_eq($$select tablename::text from pg_publication_tables
  where pubname = 'supabase_realtime' and tablename in ('appointments', 'queue_states', 'notifications')$$,
  $$values ('appointments'), ('queue_states'), ('notifications')$$, 'janji, antrean, dan notifikasi masuk publikasi realtime');
select ok(not has_schema_privilege('authenticated', 'cron', 'USAGE') and not has_schema_privilege('anon', 'cron', 'USAGE'),
  'peran API tidak bisa memakai pg_cron');
select ok(not has_function_privilege('authenticated', 'private.nightly_cleanup()', 'EXECUTE')
          and not has_function_privilege('anon', 'private.nightly_cleanup()', 'EXECUTE'),
  'pembersihan malam tidak bisa dipanggil peran API');

select * from finish();
rollback;
