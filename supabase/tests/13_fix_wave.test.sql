-- Perbaikan tinjauan akhir: durasi slot bawaan 30, update_doctor (spesialisasi), pembersihan invite_attempts,
-- resolve_report/suspend_clinic atas target yang sudah tersembunyi atau beku.
begin;
select plan(25);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;
grant execute on function pg_temp.id(text) to anon, authenticated;

-- Durasi slot bawaan -----------------------------------------------------------------------------------
select is((select column_default from information_schema.columns
           where table_schema = 'public' and table_name = 'doctors' and column_name = 'slot_minutes'), '30',
  'kolom slot_minutes bawaan 30');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'dn', public.add_doctor(jsonb_build_object('name', 'dr. Uji Slot Bawaan',
  'specialty_id', (select id from public.specialties where name = 'Umum'), 'email', 'slotbawaan@uji.klinikku.invalid',
  'sip', 'UJI/SIP/SLOT', 'sip_expires_on', '2099-12-31'))$$, 'klinik menambah dokter tanpa durasi');
select lives_ok($$insert into vals select 'dx', public.add_doctor(jsonb_build_object('name', 'dr. Uji Slot Eksplisit',
  'specialty_id', (select id from public.specialties where name = 'Umum'), 'email', 'slotekspl@uji.klinikku.invalid',
  'sip', 'UJI/SIP/SLOT2', 'sip_expires_on', '2099-12-31', 'slot_minutes', 20))$$, 'klinik menambah dokter dengan durasi 20');
reset role;
select is((select slot_minutes from public.doctors where id = pg_temp.id('dn')), 30, 'dokter baru tanpa durasi mendapat 30 menit');
select is((select slot_minutes from public.doctors where id = pg_temp.id('dx')), 20, 'durasi eksplisit dihormati');
select ok(has_function_privilege('authenticated', 'public.add_doctor(jsonb)', 'EXECUTE')
          and not has_function_privilege('anon', 'public.add_doctor(jsonb)', 'EXECUTE'), 'ACL add_doctor tetap');

-- update_doctor: spesialisasi memicu pemeriksaan ulang; tarif/bio/durasi tidak ----------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001',
  '{"fee":175000,"bio":"Bio lain","slot_minutes":25}')$$, 'tarif, bio, durasi diubah');
select is((select status from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'), 'approved',
  'tarif/bio/durasi: tetap approved');
select lives_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001',
  jsonb_build_object('specialty_id', (select id from public.specialties where name = 'Anak')))$$,
  'spesialisasi yang sama dikirim ulang');
select is((select status from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'), 'approved',
  'spesialisasi sama: tetap approved');
select lives_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001',
  jsonb_build_object('specialty_id', (select id from public.specialties where name = 'Gigi')))$$, 'klinik mengganti spesialisasi');
select is((select status from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'), 'pending',
  'ganti spesialisasi: kembali pending');
reset role;

-- nightly_cleanup memangkas invite_attempts -----------------------------------------------------------------
insert into public.invite_attempts (user_id, attempted_at) values
  (tests.uid('patient_a'), '2026-12-08 03:00:00+00'),
  (tests.uid('patient_a'), '2026-12-10 03:00:00+00'),
  (tests.uid('patient_b'), '2026-12-11 02:00:00+00');
select lives_ok($$select private.nightly_cleanup()$$, 'pembersihan malam berjalan');
select is((select count(*)::int from public.invite_attempts where attempted_at < '2026-12-09 03:00:00+00'), 0,
  'percobaan undangan lebih tua dari 2 hari dihapus');
select is((select count(*)::int from public.invite_attempts), 2, 'percobaan yang lebih baru dipertahankan');

-- Laporan atas target yang sudah tersembunyi / beku ---------------------------------------------------------
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, completed_at)
values
  ('ef000000-0000-4000-8000-0000000000a1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', false,
   'completed', '2026-12-11 01:20+00');
insert into public.reviews (id, appointment_id, clinic_id, user_id, rating, body, reviewer_name, posted_on, hidden_at)
values ('ef100000-0000-4000-8000-0000000000a1', 'ef000000-0000-4000-8000-0000000000a1',
  'c0000000-0000-4000-8000-00000000000a', tests.uid('patient_a'), 4, 'Ulasan sudah disembunyikan', 'S*** A***',
  '2026-12-11', '2026-12-11 02:00+00');
insert into public.abuse_reports (id, reporter_id, review_id, reason) values
  ('ef200000-0000-4000-8000-0000000000a1', tests.uid('patient_b'), 'ef100000-0000-4000-8000-0000000000a1', 'Ulasan menyinggung');
insert into public.abuse_reports (id, reporter_id, clinic_id, reason) values
  ('ef200000-0000-4000-8000-0000000000b1', tests.uid('patient_a'), 'c0000000-0000-4000-8000-00000000000b', 'Klinik palsu satu'),
  ('ef200000-0000-4000-8000-0000000000b2', tests.uid('patient_b'), 'c0000000-0000-4000-8000-00000000000b', 'Klinik palsu dua');

create temp table before_log as select count(*)::int as n from public.audit_logs;
grant select on before_log to authenticated;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.resolve_report('ef200000-0000-4000-8000-0000000000a1', 'hide_review', 'Sudah disembunyikan lebih dulu')$$,
  'hide_review atas ulasan yang sudah tersembunyi tidak gagal');
reset role;
select is((select status from public.abuse_reports where id = 'ef200000-0000-4000-8000-0000000000a1'), 'actioned',
  'laporan ulasan tersembunyi ditutup (actioned)');
select is((select count(*)::int - (select n from before_log) from public.audit_logs), 1, 'tepat satu baris log');

-- suspend_clinic menutup laporan terbuka tentang klinik itu.
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.suspend_clinic('c0000000-0000-4000-8000-00000000000b', 'Pembekuan langsung oleh admin')$$,
  'admin membekukan klinik langsung');
reset role;
select is((select count(*)::int from public.abuse_reports where clinic_id = 'c0000000-0000-4000-8000-00000000000b' and status = 'actioned'), 2,
  'pembekuan menutup semua laporan terbuka tentang klinik');

-- Laporan baru atas klinik yang sudah beku: resolve_report menutupnya tanpa galat.
insert into public.abuse_reports (id, reporter_id, clinic_id, reason) values
  ('ef200000-0000-4000-8000-0000000000b3', tests.uid('patient_a'), 'c0000000-0000-4000-8000-00000000000b', 'Laporan terlambat');
delete from before_log;
insert into before_log select count(*)::int from public.audit_logs;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.resolve_report('ef200000-0000-4000-8000-0000000000b3', 'suspend_clinic', 'Sudah beku sebelumnya')$$,
  'suspend_clinic atas klinik yang sudah beku tidak gagal');
reset role;
select is((select status from public.abuse_reports where id = 'ef200000-0000-4000-8000-0000000000b3'), 'actioned',
  'laporan atas klinik beku ditutup (actioned)');
select is((select count(*)::int - (select n from before_log) from public.audit_logs), 1, 'tepat satu baris log');
select is((select action from public.audit_logs order by created_at desc, id desc limit 1), 'report_closed',
  'baris log memakai report_closed');
select is((select status from public.clinics where id = 'c0000000-0000-4000-8000-00000000000b'), 'suspended', 'klinik tetap beku');

select * from finish();
rollback;
