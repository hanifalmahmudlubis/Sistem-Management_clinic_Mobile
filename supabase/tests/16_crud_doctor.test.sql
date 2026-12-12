-- CRUD peran dokter: membaca yang boleh, menulis hanya rekam medis dan antreannya. Hanya mengisi celah; sel lain
-- ada di berkas 01-13 (lihat docs/TEST_MATRIX.md).
begin;
select plan(60);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status)
values ('ea160000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  '2026-12-11 04:00+00', '2026-12-11 04:15+00', 'confirmed');
insert into public.appointment_notes (appointment_id, complaint) values ('ea160000-0000-4000-8000-000000000001', 'Demam');
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
values ('d0000000-0000-4000-8000-000000000001', 5, '18:00', '19:00');
insert into public.services (id, clinic_id, name, price)
values ('ea160000-0000-4000-8000-0000000000c1', 'c0000000-0000-4000-8000-00000000000a', 'Layanan Uji CRUD', 50000);
insert into public.medical_records (id, appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, assessment)
values ('ea160000-0000-4000-8000-0000000000d1', 'ea160000-0000-4000-8000-000000000001', tests.uid('doctor_a'),
  tests.uid('patient_a'), 'Uji patient_a', 'dr. Uji Andalas', 'Contoh Klinik Uji Alfa', 'Uji');

select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');

-- Baca ------------------------------------------------------------------------------------------------------
select results_eq($$select weekday::int from public.doctor_sessions
  where doctor_id = 'd0000000-0000-4000-8000-000000000001' and start_time = '18:00'$$, $$values (5)$$, 'dokter R jadwalnya');
select results_eq($$select id from public.medical_records$$, $$values ('ea160000-0000-4000-8000-0000000000d1'::uuid)$$,
  'dokter R rekam medis tulisannya');
select is_empty($$select id from public.services$$, 'dokter R daftar tarif: nol baris');
select is_empty($$select id from public.notifications$$, 'dokter tidak membaca notifikasi pasien');

-- Tulis langsung dilarang ----------------------------------------------------------------------------------
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000001', 6, '08:00', '09:00')$$, '42501', null, 'dokter C jadwal ditolak');
select throws_ok($$update public.doctor_sessions set end_time = '20:00'$$, '42501', null, 'dokter U jadwal ditolak');
select throws_ok($$delete from public.doctor_sessions$$, '42501', null, 'dokter D jadwal ditolak');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000001', '[]')$$, 'P0001', 'forbidden',
  'dokter tidak bisa menyimpan jadwal (hanya baca)');
select throws_ok($$insert into public.doctor_time_off (doctor_id, from_date, to_date)
  values ('d0000000-0000-4000-8000-000000000001', '2026-12-20', '2026-12-20')$$, '42501', null, 'dokter C cuti ditolak');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000001', '2026-12-20', '2026-12-20', null, true)$$,
  'P0001', 'forbidden', 'dokter tidak bisa menambah cuti');
select throws_ok($$delete from public.doctors$$, '42501', null, 'dokter D dokter ditolak');
select throws_ok($$update public.doctor_licenses set sip = 'PALSU'$$, '42501', null, 'dokter U SIP ditolak');
select is_empty($$update public.clinics set description = 'diretas'
  where id = 'c0000000-0000-4000-8000-00000000000a' returning id$$, 'dokter U profil klinik ditolak (nol baris)');
select throws_ok($$insert into public.appointments (clinic_id, doctor_id, patient_name, starts_at, ends_at)
  values ('c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001', 'x x', '2026-12-20 01:00+00',
  '2026-12-20 01:15+00')$$, '42501', null, 'dokter C janji ditolak');
select throws_ok($$update public.appointments set status = 'completed'$$, '42501', null, 'dokter U janji langsung ditolak');
select throws_ok($$delete from public.appointments$$, '42501', null, 'dokter D janji ditolak');
select is_empty($$update public.appointment_notes set complaint = 'x' returning appointment_id$$,
  'dokter U keluhan ditolak (nol baris)');
select throws_ok($$delete from public.appointment_notes$$, '42501', null, 'dokter D keluhan ditolak');
select throws_ok($$insert into public.health_profiles (user_id, gender) values (auth.uid(), 'L')$$, '42501', null,
  'dokter C profil kesehatan ditolak');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Titipan dokter', 1)$$, '42501', null, 'dokter C layanan ditolak');
select is_empty($$update public.services set price = 1 returning id$$, 'dokter U layanan ditolak (nol baris)');
select throws_ok($$insert into public.record_addenda (record_id, author_id, body)
  values ('ea160000-0000-4000-8000-0000000000d1', auth.uid(), 'langsung')$$, '42501', null,
  'dokter C catatan tambahan langsung ditolak (lewat add_addendum)');
select throws_ok($$insert into public.favorites (user_id, clinic_id)
  values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$, '42501', null, 'dokter tidak punya favorit');
select throws_ok($$delete from public.reviews$$, '42501', null, 'dokter D ulasan ditolak');
select is_empty($$select id from public.abuse_reports$$, 'dokter tidak membaca laporan');

-- Aksi klinik ----------------------------------------------------------------------------------------------
select throws_ok($$select public.clinic_cancel('ea160000-0000-4000-8000-000000000001', 'Alasan')$$, 'P0001', 'forbidden',
  'dokter tidak bisa membatalkan janji');
select throws_ok($$select public.mark_no_show('ea160000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'dokter tidak bisa menandai tidak hadir');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji', '081200000000', null)$$,
  'P0001', 'forbidden', 'dokter tidak bisa menambah pasien langsung');
select throws_ok($$select * from public.time_off_conflicts('d0000000-0000-4000-8000-000000000001', '2026-12-12', '2026-12-13')$$,
  'P0001', 'forbidden', 'dokter tidak memakai pemeriksaan bentrok cuti');
select throws_ok($$select public.add_doctor('{"name":"dr. Liar"}')$$, 'P0001', 'forbidden', 'dokter tidak bisa add_doctor');
select throws_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001', '{"fee":1}')$$, 'P0001', 'forbidden',
  'dokter tidak mengubah profil dokternya');
select throws_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', false)$$, 'P0001', 'forbidden',
  'dokter tidak bisa menonaktifkan');
select throws_ok($$select public.create_doctor_invite('d0000000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'dokter tidak bisa membuat undangan');
select throws_ok($$select public.request_clinic_change('{"name":"Liar"}')$$, 'P0001', 'forbidden',
  'dokter tidak bisa mengusulkan perubahan');
select throws_ok($$select public.void_invoice(gen_random_uuid(), 'Alasan dokter')$$, 'P0001', 'forbidden',
  'dokter tidak bisa membatalkan tagihan');
select throws_ok($$select public.reply_review(gen_random_uuid(), 'x')$$, 'P0001', 'forbidden', 'dokter tidak bisa membalas ulasan');

-- Aksi pasien ----------------------------------------------------------------------------------------------
select throws_ok($$select public.add_review('ea160000-0000-4000-8000-000000000001', 5, 'x')$$, 'P0001', 'forbidden',
  'dokter tidak bisa menulis ulasan');
select throws_ok($$select public.create_patient_code()$$, 'P0001', 'forbidden', 'dokter tidak membuat kode pasien');
select throws_ok($$select public.cancel_my_appointment('ea160000-0000-4000-8000-000000000001')$$, 'P0001', 'not_found',
  'dokter tidak bisa membatalkan atas nama pasien');
select throws_ok($$select public.reschedule('ea160000-0000-4000-8000-000000000001', '2026-12-12 01:00+00')$$, 'P0001',
  'forbidden', 'dokter tidak bisa mengubah jadwal pasien');
select throws_ok($$select public.complete_profile('Dokter Uji', '081200000000', true)$$, 'P0001', 'account_in_use',
  'dokter tidak membuat profil pasien');
select throws_ok($$select public.accept_doctor_invite('ABCD2345')$$, 'P0001', 'account_in_use',
  'dokter terhubung tidak menerima undangan lagi');

-- Aksi admin -----------------------------------------------------------------------------------------------
select throws_ok($$select public.resolve_report(gen_random_uuid(), 'dismiss', null)$$, 'P0001', 'forbidden',
  'dokter tidak bisa menindak laporan');
select throws_ok($$select public.hide_review(gen_random_uuid(), 'Alasan cukup')$$, 'P0001', 'forbidden',
  'dokter tidak bisa menyembunyikan ulasan');
select throws_ok($$select public.add_admin_note('clinic', gen_random_uuid(), 'catatan')$$, 'P0001', 'forbidden',
  'dokter tidak bisa add_admin_note');
select throws_ok($$select public.suspend_clinic('c0000000-0000-4000-8000-00000000000a', 'Alasan')$$, 'P0001', 'forbidden',
  'dokter tidak bisa membekukan');
select throws_ok($$select public.decide_doctor('d0000000-0000-4000-8000-000000000001', false, 'Alasan')$$, 'P0001',
  'forbidden', 'dokter tidak bisa decide_doctor');

-- Profil orang lain, panel admin, dan pemberitahuan --------------------------------------------------------
reset role;
update public.clinics set status = 'submitted' where id = 'c0000000-0000-4000-8000-00000000000b';
insert into public.clinic_changes (id, clinic_id, payload)
values ('ea160000-0000-4000-8000-0000000000f1', 'c0000000-0000-4000-8000-00000000000a', '{"name":"Nama Usulan"}');
insert into public.notifications (id, user_id, title, body)
values ('ea160000-0000-4000-8000-0000000000c9', tests.uid('patient_a'), 'Uji', 'Untuk pasien');
select private.log('uji', 'clinic', 'c0000000-0000-4000-8000-00000000000a', 'uji dokter');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select id from public.profiles$$, $$values (tests.uid('doctor_a'))$$, 'dokter hanya membaca profilnya');
select is_empty($$select id from public.clinics where status = 'submitted'$$, 'dokter tidak melihat antrean pemeriksaan klinik');
select throws_ok($$select public.decide_clinic('c0000000-0000-4000-8000-00000000000b', 'rejected', 'Alasan', null)$$,
  'P0001', 'forbidden', 'dokter tidak bisa memutuskan klinik');
select is_empty($$select id from public.clinic_changes$$, 'dokter tidak membaca usulan perubahan');
select throws_ok($$select public.decide_clinic_change('ea160000-0000-4000-8000-0000000000f1', true, null)$$, 'P0001',
  'forbidden', 'dokter tidak bisa memutuskan usulan');
select is_empty($$select id from public.audit_logs$$, 'dokter tidak membaca log tindakan');
select is_empty($$update public.notifications set read_at = now()
  where id = 'ea160000-0000-4000-8000-0000000000c9' returning id$$, 'dokter tidak bisa menandai pemberitahuan pasien');
select throws_ok($$delete from public.notifications$$, '42501', null, 'dokter D pemberitahuan ditolak');

-- Katalog tetap terbaca dokter; direktori hanya disembunyikan admin ----------------------------------------
reset role;
insert into public.reviews (appointment_id, clinic_id, user_id, rating, body, reviewer_name, posted_on)
values ('ea160000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a', tests.uid('patient_a'), 5,
  'Ulasan uji dokter', 'S*** A***', '2026-12-11');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select isnt_empty($$select id from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$, 'dokter R klinik approved');
select isnt_empty($$select id from public.specialties$$, 'dokter R spesialisasi');
select isnt_empty($$select id from public.directory_clinics$$, 'dokter R direktori');
select isnt_empty($$select id from public.reviews where body = 'Ulasan uji dokter'$$, 'dokter R ulasan klinik');
select throws_ok($$select public.hide_directory_clinic(gen_random_uuid(), 'Alasan cukup')$$, 'P0001', 'forbidden',
  'dokter tidak bisa menyembunyikan entri direktori');

select * from finish();
rollback;
