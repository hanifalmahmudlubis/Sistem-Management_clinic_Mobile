-- CRUD peran admin: memutuskan lewat fungsi (tercatat di log), tanpa tulis langsung dan tanpa data pasien. Hanya
-- mengisi celah; sel lain ada di berkas 01-13 (lihat docs/TEST_MATRIX.md).
begin;
select plan(66);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status)
values ('ea170000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  '2026-12-11 04:00+00', '2026-12-11 04:15+00', 'confirmed');
insert into public.services (clinic_id, name, price)
values ('c0000000-0000-4000-8000-00000000000a', 'Layanan Uji CRUD', 50000);
insert into public.clinic_changes (id, clinic_id, payload)
values ('ea170000-0000-4000-8000-0000000000f1', 'c0000000-0000-4000-8000-00000000000a', '{"name":"Nama Usulan"}');
insert into public.clinic_checks (clinic_id, license_ok, nib_ok, sip_ok, phone_ok, phone_source, admin_id)
values ('c0000000-0000-4000-8000-00000000000a', true, true, true, true, 'Sumber uji CRUD', tests.uid('admin'));
insert into public.abuse_reports (id, reporter_id, clinic_id, reason)
values ('ea170000-0000-4000-8000-0000000000b1', tests.uid('patient_a'), 'c0000000-0000-4000-8000-00000000000a',
  'Laporan uji CRUD');

create temp table mark as select count(*)::int as n from public.audit_logs;

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');

-- Baca yang menjadi tugasnya --------------------------------------------------------------------------------
select results_eq($$select phone_source from public.clinic_checks where clinic_id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values ('Sumber uji CRUD'::text)$$, 'admin R catatan pemeriksaan');
select results_eq($$select status from public.clinic_changes where id = 'ea170000-0000-4000-8000-0000000000f1'$$,
  $$values ('pending'::text)$$, 'admin R usulan perubahan');
select is_empty($$select id from public.services$$, 'admin R daftar tarif: nol baris');
select is_empty($$select doctor_id from public.doctor_time_off$$, 'admin tidak membaca cuti dokter');

-- Catatan admin untuk setiap jenis target (C log lewat fungsi) ---------------------------------------------
select lives_ok($$select public.add_admin_note('doctor', 'd0000000-0000-4000-8000-000000000001', 'Catatan dokter')$$,
  'catatan untuk dokter');
select lives_ok($$select public.add_admin_note('user', tests.uid('clinic_a'), 'Reset authenticator mitra')$$,
  'catatan untuk akun');
select lives_ok($$select public.add_admin_note('clinic_change', 'ea170000-0000-4000-8000-0000000000f1', 'Catatan usulan')$$,
  'catatan untuk usulan');
select throws_ok($$select public.add_admin_note('clinic', 'c0000000-0000-4000-8000-00000000000a', repeat('x', 1001))$$,
  'P0001', 'reason_required', 'catatan lebih dari 1000 karakter ditolak');
reset role;
select is((select count(*)::int from public.audit_logs) - (select n from mark), 3, 'tiga catatan, tiga baris log');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');

-- Tidak ada tulis langsung ----------------------------------------------------------------------------------
select is_empty($$update public.clinics set description = 'x'
  where id = 'c0000000-0000-4000-8000-00000000000a' returning id$$, 'admin U klinik langsung: nol baris');
select throws_ok($$update public.clinics set status = 'approved'$$, '42501', null, 'admin U status klinik langsung ditolak');
select throws_ok($$delete from public.clinics$$, '42501', null, 'admin D klinik ditolak (cukup dibekukan)');
select throws_ok($$update public.doctors set status = 'approved'$$, '42501', null, 'admin U dokter langsung ditolak');
select throws_ok($$delete from public.doctors$$, '42501', null, 'admin D dokter ditolak');
select throws_ok($$update public.clinic_licenses set nib = '1111111111111'$$, '42501', null, 'admin U izin ditolak');
select throws_ok($$delete from public.clinic_licenses$$, '42501', null, 'admin D izin ditolak');
select throws_ok($$update public.clinic_changes set status = 'approved'$$, '42501', null, 'admin U usulan langsung ditolak');
select throws_ok($$delete from public.clinic_changes$$, '42501', null, 'admin D usulan ditolak');
select throws_ok($$update public.clinic_checks set phone_source = 'x'$$, '42501', null, 'admin U pemeriksaan ditolak');
select throws_ok($$delete from public.clinic_checks$$, '42501', null, 'admin D pemeriksaan ditolak');
select throws_ok($$delete from public.reviews$$, '42501', null, 'admin D ulasan ditolak (cukup disembunyikan)');
select throws_ok($$update public.reviews set body = 'x'$$, '42501', null, 'admin U ulasan ditolak');
select throws_ok($$update public.abuse_reports set status = 'dismissed'$$, '42501', null, 'admin U laporan langsung ditolak');
select throws_ok($$delete from public.abuse_reports$$, '42501', null, 'admin D laporan ditolak');
select throws_ok($$delete from public.directory_clinics$$, '42501', null, 'admin D direktori ditolak (cukup disembunyikan)');
select throws_ok($$delete from public.profiles$$, '42501', null, 'admin D profil ditolak');
select throws_ok($$insert into public.specialties (name) values ('Spesialis Liar')$$, '42501', null, 'admin C spesialisasi ditolak');
select throws_ok($$delete from public.appointments$$, '42501', null, 'admin D janji ditolak');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Titipan admin', 1)$$, '42501', null, 'admin C layanan ditolak');
select throws_ok($$insert into public.favorites (user_id, clinic_id)
  values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$, '42501', null, 'admin tidak punya favorit');
select throws_ok($$insert into public.health_profiles (user_id, gender) values (auth.uid(), 'L')$$, '42501', null,
  'admin tidak punya profil kesehatan');

-- Aksi klinik, dokter, pasien ditolak -----------------------------------------------------------------------
select throws_ok($$select public.check_in('ABCDEF')$$, 'P0001', 'forbidden', 'admin tidak check-in');
select throws_ok($$select public.clinic_cancel('ea170000-0000-4000-8000-000000000001', 'Alasan')$$, 'P0001', 'forbidden',
  'admin tidak membatalkan janji');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji', '081200000000', null)$$,
  'P0001', 'forbidden', 'admin tidak menambah pasien');
select throws_ok($$select public.add_doctor('{"name":"dr. Liar"}')$$, 'P0001', 'forbidden', 'admin tidak add_doctor');
select throws_ok($$select public.call_next()$$, 'P0001', 'forbidden', 'admin tidak call_next');
select throws_ok($$select public.create_patient_code()$$, 'P0001', 'forbidden', 'admin tidak membuat kode pasien');
select throws_ok($$select public.start_clinic(null)$$, 'P0001', 'account_in_use', 'akun admin tidak mendaftarkan klinik');
select throws_ok($$select public.accept_doctor_invite('ABCD2345')$$, 'P0001', 'account_in_use', 'akun admin tidak menjadi dokter');
select throws_ok($$select public.complete_profile('Admin Uji', '081200000000', true)$$, 'P0001', 'account_in_use',
  'akun admin tidak membuat profil pasien');

-- Admin tanpa sesi kuat: semua keputusan ditolak -------------------------------------------------------------
select tests.login(tests.uid('admin'), 'aal1', '{password}');
select throws_ok($$select public.decide_clinic_change('ea170000-0000-4000-8000-0000000000f1', true, null)$$, 'P0001',
  'forbidden', 'aal1: decide_clinic_change ditolak');
select throws_ok($$select public.resolve_report('ea170000-0000-4000-8000-0000000000b1', 'dismiss', null)$$, 'P0001',
  'forbidden', 'aal1: resolve_report ditolak');
select throws_ok($$select public.suspend_clinic('c0000000-0000-4000-8000-00000000000a', 'Alasan')$$, 'P0001', 'forbidden',
  'aal1: suspend_clinic ditolak');
select throws_ok($$select public.reactivate_clinic('c0000000-0000-4000-8000-00000000000a', null)$$, 'P0001', 'forbidden',
  'aal1: reactivate_clinic ditolak');
select throws_ok($$select public.hide_review(gen_random_uuid(), 'Alasan cukup')$$, 'P0001', 'forbidden',
  'aal1: hide_review ditolak');
select is_empty($$select id from public.abuse_reports$$, 'aal1: nol baris laporan');

-- Operasional klinik, dokter, dan pasien bukan wewenang admin ----------------------------------------------
reset role;
insert into public.queue_states (doctor_id, queue_date) values ('d0000000-0000-4000-8000-000000000001', '2026-12-11');
insert into public.notifications (id, user_id, title, body)
values ('ea170000-0000-4000-8000-0000000000c9', tests.uid('patient_a'), 'Uji', 'Untuk pasien');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.reply_review(gen_random_uuid(), 'x')$$, 'P0001', 'forbidden', 'admin tidak membalas ulasan');
select throws_ok($$select public.request_clinic_change('{"name":"Liar"}')$$, 'P0001', 'forbidden',
  'admin tidak mengusulkan perubahan');
select throws_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001', '{"fee":1}')$$, 'P0001', 'forbidden',
  'admin tidak mengubah dokter');
select throws_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', false)$$, 'P0001', 'forbidden',
  'admin tidak menonaktifkan dokter');
select throws_ok($$select public.create_doctor_invite('d0000000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'admin tidak membuat undangan');
select throws_ok($$select public.save_doctor_sessions('d0000000-0000-4000-8000-000000000001', '[]')$$, 'P0001', 'forbidden',
  'admin tidak mengubah jadwal dokter');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000001', '2026-12-20', '2026-12-20', null, true)$$,
  'P0001', 'forbidden', 'admin tidak menambah cuti');
select throws_ok($$select public.cancel_my_appointment('ea170000-0000-4000-8000-000000000001')$$, 'P0001', 'not_found',
  'admin tidak membatalkan sebagai pasien');
select throws_ok($$select public.reschedule('ea170000-0000-4000-8000-000000000001', '2026-12-12 01:00+00')$$, 'P0001',
  'forbidden', 'admin tidak mengubah jadwal pasien');
select throws_ok($$select public.mark_no_show('ea170000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'admin tidak menandai tidak hadir');
select is_empty($$select doctor_id from public.queue_states$$, 'admin tidak membaca antrean');
select throws_ok($$select public.add_addendum(gen_random_uuid(), 'x')$$, 'P0001', 'forbidden',
  'admin tidak menambah catatan rekam medis');
select throws_ok($$select public.pay_invoice(gen_random_uuid(), 'cash')$$, 'P0001', 'forbidden', 'admin tidak melunasi tagihan');
select is_empty($$update public.notifications set read_at = now()
  where id = 'ea170000-0000-4000-8000-0000000000c9' returning id$$, 'admin tidak menandai pemberitahuan pasien');

reset role;
insert into public.appointment_notes (appointment_id, complaint) values ('ea170000-0000-4000-8000-000000000001', 'Rahasia');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select isnt_empty($$select id from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'$$, 'admin R dokter');
select isnt_empty($$select id from public.specialties$$, 'admin R spesialisasi');
select is_empty($$update public.appointment_notes set complaint = 'x' returning appointment_id$$,
  'admin U keluhan ditolak (nol baris)');
select throws_ok($$select public.add_review('ea170000-0000-4000-8000-000000000001', 5, 'x')$$, 'P0001', 'forbidden',
  'admin tidak menulis ulasan');
select throws_ok($$select public.void_invoice(gen_random_uuid(), 'Alasan admin')$$, 'P0001', 'forbidden',
  'admin tidak membatalkan tagihan');
select throws_ok($$select public.submit_record('ea170000-0000-4000-8000-000000000001', '{"assessment":"x"}')$$, 'P0001',
  'forbidden', 'admin tidak mengisi rekam medis');

select * from finish();
rollback;
