-- CRUD peran klinik: yang diizinkan berjalan, yang dilarang ditolak. Hanya mengisi celah; sel lain ada di
-- berkas 01-13 (lihat docs/TEST_MATRIX.md).
begin;
select plan(50);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  status, completed_at)
values
  ('ea150000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', 'completed',
   '2026-12-11 01:20+00');
insert into public.appointment_notes (appointment_id, complaint)
values ('ea150000-0000-4000-8000-000000000001', 'Rahasia');
insert into public.services (id, clinic_id, name, price)
values ('ea150000-0000-4000-8000-0000000000c1', 'c0000000-0000-4000-8000-00000000000a', 'Layanan Uji CRUD', 50000);
insert into public.invoices (id, clinic_id, appointment_id, patient_id, patient_name, number, total)
values ('ea150000-0000-4000-8000-0000000000d1', 'c0000000-0000-4000-8000-00000000000a',
  'ea150000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Siti Aminah', 'INV-20261211-815', 50000);
insert into public.invoice_items (invoice_id, name, price, qty)
values ('ea150000-0000-4000-8000-0000000000d1', 'Konsultasi', 50000, 1);
insert into public.reviews (id, appointment_id, clinic_id, user_id, rating, body, reviewer_name, posted_on)
values ('ea150000-0000-4000-8000-0000000000e1', 'ea150000-0000-4000-8000-000000000001',
  'c0000000-0000-4000-8000-00000000000a', tests.uid('patient_a'), 4, 'Baik', 'S*** A***', '2026-12-11');
insert into public.clinic_changes (id, clinic_id, payload)
values ('ea150000-0000-4000-8000-0000000000f1', 'c0000000-0000-4000-8000-00000000000a', '{"name":"Nama Usulan"}');
insert into public.clinic_checks (clinic_id, license_ok, nib_ok, sip_ok, phone_ok, phone_source, admin_id)
values ('c0000000-0000-4000-8000-00000000000a', true, true, true, true, 'Sumber uji CRUD', tests.uid('admin'));
insert into public.doctor_time_off (id, doctor_id, from_date, to_date)
values ('ea150000-0000-4000-8000-0000000000a1', 'd0000000-0000-4000-8000-000000000001', '2026-12-30', '2026-12-30');
insert into public.abuse_reports (id, reporter_id, clinic_id, reason)
values ('ea150000-0000-4000-8000-0000000000b1', tests.uid('patient_a'), 'c0000000-0000-4000-8000-00000000000a',
  'Laporan uji CRUD');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');

-- Tulis langsung yang dilarang -----------------------------------------------------------------------------
select throws_ok($$delete from public.clinics where id = private.my_clinic()$$, '42501', null, 'klinik D klinik ditolak');
select throws_ok($$insert into public.doctors (clinic_id, name, specialty_id)
  values (private.my_clinic(), 'dr. Langsung', 1)$$, '42501', null, 'klinik C dokter langsung ditolak (lewat add_doctor)');
select throws_ok($$delete from public.doctors$$, '42501', null, 'klinik D dokter ditolak (cukup dinonaktifkan)');
select throws_ok($$update public.doctor_licenses set sip = 'PALSU'$$, '42501', null, 'klinik U SIP langsung ditolak');
select throws_ok($$delete from public.doctor_licenses$$, '42501', null, 'klinik D SIP ditolak');
select throws_ok($$delete from public.clinic_licenses$$, '42501', null, 'klinik D izin ditolak');
select throws_ok($$update public.clinic_changes set status = 'approved'$$, '42501', null,
  'klinik U usulan perubahan ditolak (hanya admin)');
select throws_ok($$delete from public.clinic_changes$$, '42501', null, 'klinik D usulan perubahan ditolak');
select is_empty($$select clinic_id from public.clinic_checks$$, 'klinik tidak membaca catatan pemeriksaan admin');
select throws_ok($$update public.doctor_time_off set to_date = '2027-01-01'$$, '42501', null, 'klinik U cuti ditolak');
select throws_ok($$delete from public.doctor_time_off$$, '42501', null, 'klinik D cuti ditolak');
select throws_ok($$insert into public.appointments (clinic_id, doctor_id, patient_name, starts_at, ends_at)
  values (private.my_clinic(), 'd0000000-0000-4000-8000-000000000001', 'x x', '2026-12-20 01:00+00', '2026-12-20 01:15+00')$$,
  '42501', null, 'klinik C janji langsung ditolak');
select throws_ok($$delete from public.appointments$$, '42501', null, 'klinik D janji ditolak');
select throws_ok($$insert into public.appointment_notes (appointment_id, complaint)
  values ('ea150000-0000-4000-8000-000000000001', 'x')$$, '42501', null, 'klinik C keluhan ditolak');
select is_empty($$update public.appointment_notes set complaint = 'x' returning appointment_id$$,
  'klinik U keluhan ditolak (nol baris)');
select throws_ok($$delete from public.invoices$$, '42501', null, 'klinik D tagihan ditolak (cukup dibatalkan)');
select throws_ok($$delete from public.invoice_items$$, '42501', null, 'klinik D rincian tagihan ditolak');
select throws_ok($$delete from public.reviews$$, '42501', null, 'klinik D ulasan ditolak');
select is_empty($$select id from public.abuse_reports$$, 'klinik tidak membaca laporan');
select throws_ok($$delete from public.abuse_reports$$, '42501', null, 'klinik D laporan ditolak');
select throws_ok($$delete from public.notifications$$, '42501', null, 'klinik D notifikasi ditolak');
select throws_ok($$delete from public.specialties$$, '42501', null, 'klinik D spesialisasi ditolak');

-- Fungsi peran lain ditolak --------------------------------------------------------------------------------
select throws_ok($$select public.resolve_report('ea150000-0000-4000-8000-0000000000b1', 'dismiss', null)$$, 'P0001',
  'forbidden', 'klinik tidak bisa menindak laporan');
select throws_ok($$select public.add_admin_note('clinic', private.my_clinic(), 'catatan')$$, 'P0001', 'forbidden',
  'klinik tidak bisa add_admin_note');
select throws_ok($$select public.add_review('ea150000-0000-4000-8000-000000000001', 5, 'x')$$, 'P0001', 'forbidden',
  'klinik tidak bisa menulis ulasan');
select throws_ok($$select public.accept_doctor_invite('ABCD2345')$$, 'P0001', 'account_in_use',
  'akun klinik tidak bisa menjadi dokter');
select throws_ok($$select public.submit_record('ea150000-0000-4000-8000-000000000001', '{"assessment":"x"}')$$, 'P0001',
  'forbidden', 'klinik tidak bisa menulis rekam medis');

-- Ulasan: klinik membaca dan membalas ulasannya sendiri, juga saat izinnya kedaluwarsa (tidak bisa menerima
-- janji baru, tetapi ulasan lama tetap miliknya untuk dibalas).
reset role;
update public.clinics set license_expires_on = '2026-12-10' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.anon();
select is_empty($$select id from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000a'$$,
  'klinik berizin kedaluwarsa: ulasan tidak tampil untuk tamu');
reset role;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select rating, body from public.reviews where clinic_id = private.my_clinic()$$,
  $$values (4, 'Baik'::text)$$, 'klinik berizin kedaluwarsa tetap membaca ulasannya');
select lives_ok($$select public.reply_review('ea150000-0000-4000-8000-0000000000e1', 'Terima kasih')$$,
  'klinik berizin kedaluwarsa tetap bisa membalas');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000a'$$,
  'klinik lain tidak membaca ulasan klinik berizin kedaluwarsa');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select is_empty($$select id from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000a'$$,
  'klinik tanpa authenticator tidak mendapat akses pemilik');
reset role;
update public.reviews set hidden_at = now() where id = 'ea150000-0000-4000-8000-0000000000e1';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.reviews where clinic_id = private.my_clinic()$$,
  'ulasan yang disembunyikan admin tidak terbaca klinik');
reset role;
update public.clinics set license_expires_on = '2099-12-31' where id = 'c0000000-0000-4000-8000-00000000000a';

-- Klinik dibekukan: tidak bisa menulis apa pun -------------------------------------------------------------
update public.clinics set status = 'suspended', status_reason = 'Uji' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_doctor('{"name":"dr. Beku"}')$$, 'P0001', 'forbidden', 'dibekukan: tambah dokter ditolak');
select throws_ok($$select public.update_doctor('d0000000-0000-4000-8000-000000000001', '{"fee":1}')$$, 'P0001', 'forbidden',
  'dibekukan: ubah dokter ditolak');
select throws_ok($$select public.set_doctor_active('d0000000-0000-4000-8000-000000000001', false)$$, 'P0001', 'forbidden',
  'dibekukan: nonaktifkan dokter ditolak');
select throws_ok($$select public.create_doctor_invite('d0000000-0000-4000-8000-000000000001')$$, 'P0001', 'forbidden',
  'dibekukan: undangan ditolak');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values (private.my_clinic(), 'Layanan beku', 1)$$, '42501', null, 'dibekukan: tambah layanan ditolak');
select is_empty($$update public.services set price = 1 returning id$$, 'dibekukan: ubah layanan ditolak (nol baris)');
select throws_ok($$select public.add_time_off('d0000000-0000-4000-8000-000000000001', '2026-12-31', '2026-12-31', null, true)$$,
  'P0001', 'forbidden', 'dibekukan: cuti ditolak');
select throws_ok($$select public.reply_review('ea150000-0000-4000-8000-0000000000e1', 'x')$$, 'P0001', 'forbidden',
  'dibekukan: balas ulasan ditolak');
select throws_ok($$select public.add_walk_in('d0000000-0000-4000-8000-000000000001', 'Uji', '081200000000', null)$$,
  'P0001', 'forbidden', 'dibekukan: pasien langsung ditolak');
select throws_ok($$select public.pay_invoice('ea150000-0000-4000-8000-0000000000d1', 'cash')$$, 'P0001', 'forbidden',
  'dibekukan: pelunasan ditolak');

-- Janji pasien dan pemberitahuan ---------------------------------------------------------------------------
reset role;
insert into public.notifications (id, user_id, title, body)
values ('ea150000-0000-4000-8000-0000000000c9', tests.uid('patient_a'), 'Uji', 'Untuk pasien');
update public.clinics set status = 'approved', status_reason = null where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.cancel_my_appointment('ea150000-0000-4000-8000-000000000001')$$, 'P0001', 'not_found',
  'klinik tidak bisa membatalkan sebagai pasien');
select throws_ok($$select public.reschedule('ea150000-0000-4000-8000-000000000001', '2026-12-12 01:00+00')$$, 'P0001',
  'forbidden', 'klinik tidak bisa mengubah jadwal sebagai pasien');
select is_empty($$select id from public.notifications$$, 'klinik tidak membaca pemberitahuan pasien');
select is_empty($$update public.notifications set read_at = now()
  where id = 'ea150000-0000-4000-8000-0000000000c9' returning id$$, 'klinik tidak bisa menandai pemberitahuan pasien');

select isnt_empty($$select id from public.directory_clinics$$, 'klinik R direktori');
select throws_ok($$insert into public.health_profiles (user_id, gender) values (auth.uid(), 'L')$$, '42501', null,
  'klinik tidak punya profil kesehatan');
select results_eq($$select id from public.profiles$$, $$values (tests.uid('clinic_a'))$$,
  'klinik hanya membaca profilnya sendiri');

select * from finish();
rollback;
