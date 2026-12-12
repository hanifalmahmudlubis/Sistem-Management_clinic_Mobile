-- CRUD peran pasien (user): yang diizinkan berjalan, yang dilarang ditolak. Hanya mengisi celah; sel lain ada di
-- berkas 01-13 (lihat docs/TEST_MATRIX.md).
begin;
select plan(61);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status, completed_at)
select ('ea140000-0000-4000-8000-00000000000' || v.n)::uuid, 'c0000000-0000-4000-8000-00000000000a',
  'd0000000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a', '081200000000',
  timestamptz '2026-12-11 04:00+00' + v.n * interval '1 day', timestamptz '2026-12-11 04:15+00' + v.n * interval '1 day',
  v.status, case when v.status = 'completed' then timestamptz '2026-12-11 02:00+00' end
from (values (1, 'confirmed'), (2, 'checked_in'), (3, 'in_progress'), (4, 'completed')) as v (n, status);
insert into public.appointment_notes (appointment_id, complaint)
select id, 'Keluhan awal' from public.appointments where id::text like 'ea140000-%';
insert into public.notifications (id, user_id, title, body) values
  ('ea140000-0000-4000-8000-0000000000a1', tests.uid('patient_a'), 'Uji', 'Untuk A'),
  ('ea140000-0000-4000-8000-0000000000b1', tests.uid('patient_b'), 'Uji', 'Untuk B');
insert into public.services (id, clinic_id, name, price)
values ('ea140000-0000-4000-8000-0000000000c1', 'c0000000-0000-4000-8000-00000000000a', 'Layanan Uji CRUD', 50000);
insert into public.invoices (id, clinic_id, appointment_id, patient_id, patient_name, number, total)
values ('ea140000-0000-4000-8000-0000000000d1', 'c0000000-0000-4000-8000-00000000000a',
  'ea140000-0000-4000-8000-000000000004', tests.uid('patient_a'), 'Uji patient_a', 'INV-20261211-814', 50000);
insert into public.abuse_reports (id, reporter_id, clinic_id, reason)
values ('ea140000-0000-4000-8000-0000000000e1', tests.uid('patient_a'), 'c0000000-0000-4000-8000-00000000000a',
  'Laporan uji CRUD');

select tests.login(tests.uid('patient_a'));

-- Profil: baca (01), ubah lewat complete_profile; kolom tidak bisa diubah langsung -----------------------------
select lives_ok($$select public.complete_profile('Nama Baru Uji', '0813-0000-1111', true)$$,
  'user U profil: memperbarui nama dan HP');
select results_eq($$select full_name, phone, role from public.profiles$$,
  $$values ('Nama Baru Uji'::text, '081300001111'::text, 'user'::text)$$, 'perubahan profil tersimpan, peran tetap');
select throws_ok($$update public.profiles set full_name = 'Langsung'$$, '42501', null,
  'profil tidak bisa diubah langsung');

-- Profil kesehatan: C, R, U; D ditolak ---------------------------------------------------------------------
select lives_ok($$insert into public.health_profiles (user_id, gender, allergies) values (auth.uid(), 'P', 'Debu')$$,
  'user C profil kesehatan');
select lives_ok($$update public.health_profiles set birth_date = '1999-01-31', gender = 'L', allergies = null$$,
  'user U profil kesehatan');
select results_eq($$select birth_date, gender, allergies from public.health_profiles$$,
  $$values ('1999-01-31'::date, 'L'::text, null::text)$$, 'user R profil kesehatan miliknya');
select throws_ok($$update public.health_profiles set user_id = tests.uid('patient_b')$$, '42501', null,
  'pemilik profil kesehatan tidak bisa dipindah');
select throws_ok($$delete from public.health_profiles$$, '42501', null, 'user D profil kesehatan ditolak');

-- Keluhan: ubah hanya selama confirmed/checked_in ----------------------------------------------------------
select isnt_empty($$update public.appointment_notes set complaint = 'Diubah saat confirmed'
  where appointment_id = 'ea140000-0000-4000-8000-000000000001' returning appointment_id$$, 'keluhan diubah saat confirmed');
select isnt_empty($$update public.appointment_notes set complaint = 'Diubah saat checked_in'
  where appointment_id = 'ea140000-0000-4000-8000-000000000002' returning appointment_id$$, 'keluhan diubah saat checked_in');
select is_empty($$update public.appointment_notes set complaint = 'x'
  where appointment_id = 'ea140000-0000-4000-8000-000000000003' returning appointment_id$$,
  'keluhan tidak bisa diubah saat sedang diperiksa');
select is_empty($$update public.appointment_notes set complaint = 'x'
  where appointment_id = 'ea140000-0000-4000-8000-000000000004' returning appointment_id$$,
  'keluhan tidak bisa diubah setelah selesai');
select throws_ok($$insert into public.appointment_notes (appointment_id, complaint)
  values ('ea140000-0000-4000-8000-000000000001', 'x')$$, '42501', null, 'user C keluhan langsung ditolak (lewat book)');
select throws_ok($$delete from public.appointment_notes$$, '42501', null, 'user D keluhan ditolak');

-- Janji: hanya lewat fungsi --------------------------------------------------------------------------------
select throws_ok($$delete from public.appointments$$, '42501', null, 'user D janji ditolak');

-- Notifikasi: R dan tandai terbaca milik sendiri -----------------------------------------------------------
select results_eq($$select body from public.notifications$$, $$values ('Untuk A'::text)$$, 'user R notifikasi miliknya saja');
select isnt_empty($$update public.notifications set read_at = now()
  where id = 'ea140000-0000-4000-8000-0000000000a1' returning id$$, 'user menandai notifikasi sendiri terbaca');
select is_empty($$update public.notifications set read_at = now()
  where id = 'ea140000-0000-4000-8000-0000000000b1' returning id$$, 'notifikasi orang lain tidak bisa ditandai');
select throws_ok($$delete from public.notifications$$, '42501', null, 'user D notifikasi ditolak');
select throws_ok($$insert into public.notifications (user_id, title, body) values (tests.uid('patient_b'), 'x', 'x')$$,
  '42501', null, 'user C notifikasi ditolak');

-- Data klinik: baca saja -----------------------------------------------------------------------------------
select throws_ok($$insert into public.clinics (owner_id, name, kind, address, district)
  values (auth.uid(), 'Klinik Liar', 'pratama', 'Jalan Liar 1', 'Medan Kota')$$, '42501', null, 'user C klinik ditolak');
select is_empty($$update public.clinics set description = 'diretas'
  where id = 'c0000000-0000-4000-8000-00000000000a' returning id$$, 'user U klinik ditolak (nol baris)');
select throws_ok($$delete from public.clinics$$, '42501', null, 'user D klinik ditolak');
select throws_ok($$insert into public.doctors (clinic_id, name, specialty_id)
  values ('c0000000-0000-4000-8000-00000000000a', 'dr. Liar', 1)$$, '42501', null, 'user C dokter ditolak');
select throws_ok($$delete from public.doctors$$, '42501', null, 'user D dokter ditolak');
select throws_ok($$delete from public.doctor_sessions$$, '42501', null, 'user D jadwal ditolak');
select throws_ok($$update public.clinic_licenses set nib = '1111111111111'$$, '42501', null, 'user U izin klinik ditolak');
select throws_ok($$insert into public.specialties (name) values ('Spesialis Liar')$$, '42501', null,
  'user C spesialisasi ditolak');
select throws_ok($$insert into public.doctor_time_off (doctor_id, from_date, to_date)
  values ('d0000000-0000-4000-8000-000000000001', '2026-12-20', '2026-12-20')$$, '42501', null, 'user C cuti ditolak');

-- Layanan, tagihan -----------------------------------------------------------------------------------------
select is_empty($$select id from public.services$$, 'user R daftar tarif: nol baris');
select is_empty($$update public.services set price = 1 returning id$$, 'user U layanan ditolak (nol baris)');
select throws_ok($$delete from public.services$$, '42501', null, 'user D layanan ditolak');
select throws_ok($$update public.invoices set status = 'paid'$$, '42501', null, 'user U tagihan langsung ditolak');
select throws_ok($$delete from public.invoices$$, '42501', null, 'user D tagihan ditolak');
select throws_ok($$select public.pay_invoice('ea140000-0000-4000-8000-0000000000d1', 'cash')$$, 'P0001', 'forbidden',
  'user tidak bisa melunasi tagihan sendiri');
select throws_ok($$select public.void_invoice('ea140000-0000-4000-8000-0000000000d1', 'Alasan pasien')$$, 'P0001',
  'forbidden', 'user tidak bisa membatalkan tagihan sendiri');

-- Ulasan dan laporan ---------------------------------------------------------------------------------------
select throws_ok($$insert into public.reviews (appointment_id, clinic_id, user_id, rating, reviewer_name, posted_on)
  values ('ea140000-0000-4000-8000-000000000004', 'c0000000-0000-4000-8000-00000000000a', auth.uid(), 5, 'x', '2026-12-11')$$,
  '42501', null, 'user C ulasan langsung ditolak (lewat add_review)');
select throws_ok($$update public.abuse_reports set status = 'dismissed'$$, '42501', null, 'user U laporan ditolak');
select throws_ok($$delete from public.abuse_reports$$, '42501', null, 'user D laporan ditolak');

-- Aksi mitra dan admin ditolak ------------------------------------------------------------------------------
select throws_ok($$select public.call_next()$$, 'P0001', 'forbidden', 'user tidak bisa call_next');
select throws_ok($$select public.skip_patient('ea140000-0000-4000-8000-000000000002')$$, 'P0001', 'forbidden',
  'user tidak bisa skip_patient');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji', '081200000000', null)$$,
  'P0001', 'forbidden', 'user tidak bisa menambah pasien langsung');
select throws_ok($$select public.clinic_cancel('ea140000-0000-4000-8000-000000000001', 'Alasan')$$, 'P0001', 'forbidden',
  'user tidak bisa membatalkan atas nama klinik');
select throws_ok($$select public.mark_no_show('ea140000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'user tidak bisa menandai tidak hadir');
select throws_ok($$select * from public.time_off_conflicts('d0000000-0000-4000-8000-000000000001', '2026-12-12', '2026-12-13')$$,
  'P0001', 'forbidden', 'user tidak bisa melihat janji bentrok cuti');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000001', '2026-12-20', '2026-12-20', null, true)$$,
  'P0001', 'forbidden', 'user tidak bisa menambah cuti');
select throws_ok($$select public.add_doctor('{"name":"dr. Liar"}')$$, 'P0001', 'forbidden', 'user tidak bisa add_doctor');
select throws_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001', '{"fee":1}')$$, 'P0001', 'forbidden',
  'user tidak bisa update_doctor');
select throws_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', false)$$, 'P0001', 'forbidden',
  'user tidak bisa menonaktifkan dokter');
select throws_ok($$select public.create_doctor_invite('d0000000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'user tidak bisa membuat undangan');
select throws_ok($$select public.request_clinic_change('{"name":"Liar"}')$$, 'P0001', 'forbidden',
  'user tidak bisa mengusulkan perubahan klinik');
select throws_ok($$select public.save_clinic_draft('{"name":"Liar"}')$$, 'P0001', 'forbidden', 'user tidak bisa menyimpan draf klinik');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'forbidden', 'user tidak bisa mengajukan klinik');
select throws_ok($$select public.decide_doctor('d0000000-0000-4000-8000-000000000001', false, 'Alasan')$$, 'P0001',
  'forbidden', 'user tidak bisa decide_doctor');
select throws_ok($$select public.suspend_clinic('c0000000-0000-4000-8000-00000000000a', 'Alasan')$$, 'P0001', 'forbidden',
  'user tidak bisa membekukan klinik');
select throws_ok($$select public.hide_directory_clinic(gen_random_uuid(), 'Alasan cukup')$$, 'P0001', 'forbidden',
  'user tidak bisa menyembunyikan entri direktori');

-- Batas 100 favorit ----------------------------------------------------------------------------------------
reset role;
select tests._user(('fb140000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid, 'fav' || g || '@uji.klinikku.invalid')
from generate_series(1, 100) g;
insert into public.clinics (id, owner_id, name, kind, address, district, status, license_expires_on)
select ('fa140000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid,
  ('fb140000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid, 'Contoh Klinik Favorit ' || g, 'pratama',
  'Jl. Contoh Favorit', 'Medan Kota', 'approved', '2099-12-31'
from generate_series(1, 100) g;
insert into public.favorites (user_id, clinic_id)
select tests.uid('patient_a'), ('fa140000-0000-4000-8000-' || lpad(g::text, 12, '0'))::uuid from generate_series(1, 99) g;
select tests.login(tests.uid('patient_a'));
select lives_ok($$insert into public.favorites (user_id, clinic_id)
  values (auth.uid(), 'fa140000-0000-4000-8000-000000000100')$$, 'favorit ke-100 diterima');
select throws_ok($$insert into public.favorites (user_id, clinic_id)
  values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$, '42501', null, 'favorit ke-101 ditolak');

-- Usulan perubahan dan aktivasi klinik --------------------------------------------------------------------
reset role;
insert into public.clinic_changes (id, clinic_id, payload)
values ('ea140000-0000-4000-8000-0000000000f1', 'c0000000-0000-4000-8000-00000000000a', '{"name":"Nama Usulan"}');
select tests.login(tests.uid('patient_a'));
select is_empty($$select id from public.clinic_changes$$, 'user tidak membaca usulan perubahan');
select throws_ok($$select public.decide_clinic_change('ea140000-0000-4000-8000-0000000000f1', true, null)$$, 'P0001',
  'forbidden', 'user tidak bisa memutuskan usulan');
select throws_ok($$select public.reactivate_clinic('c0000000-0000-4000-8000-00000000000a', null)$$, 'P0001', 'forbidden',
  'user tidak bisa mengaktifkan klinik');

select * from finish();
rollback;
