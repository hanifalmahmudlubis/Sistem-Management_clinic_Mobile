-- Hapus akun pasien (spec §5 dan §10) dan menyembunyikan entri direktori.
begin;
select plan(87);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

-- Baris account_deleted dari proses lain (mis. tes integrasi) tidak boleh mengganggu: hitung selisih.
create temp table base_audit as select count(*)::int as n from public.audit_logs where action = 'account_deleted';

-- Pasien yang akan menghapus akun (h1), pasien lain (h2), pemilik klinik berstatus `user` (h3), dokter terhubung
-- berstatus `user` (h4).
select tests._user('b8000000-0000-4000-8000-000000000001', 'hapus.uji@uji.klinikku.invalid');
select tests._user('b8000000-0000-4000-8000-000000000002', 'lain.uji@uji.klinikku.invalid');
select tests._user('b8000000-0000-4000-8000-000000000003', 'pemohon.uji@uji.klinikku.invalid');
select tests._user('b8000000-0000-4000-8000-000000000004', 'terhubung.uji@uji.klinikku.invalid');
update public.profiles set full_name = 'Rahma Hapus Uji', phone = '081277770001', consent_at = now()
where id = 'b8000000-0000-4000-8000-000000000001';
update public.profiles set full_name = 'Lain Uji', phone = '081277770002', consent_at = now()
where id = 'b8000000-0000-4000-8000-000000000002';
insert into public.clinics (id, owner_id, name, kind, address, district, status)
values ('c0000000-0000-4000-8000-00000000000d', 'b8000000-0000-4000-8000-000000000003', 'Contoh Klinik Uji Delta',
  'pratama', 'Jl. Contoh Uji No. 4', 'Medan Baru', 'draft');
insert into public.doctors (id, clinic_id, user_id, name, specialty_id, fee, slot_minutes, status)
values ('d0000000-0000-4000-8000-000000000004', 'c0000000-0000-4000-8000-00000000000a',
  'b8000000-0000-4000-8000-000000000004', 'dr. Uji Terhubung', (select id from public.specialties where name = 'Umum'),
  100000, 15, 'approved');

-- Janji h1: p1 selesai (klinik A, dokter 1), p2 selesai (klinik B), up1 mendatang (dikonfirmasi),
-- up2 hari ini sudah check-in (antrean 1) dan mulai nanti. Janji h2: q1 selesai (klinik A).
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, completed_at, queue_no, queue_pos, queue_date)
values
  ('eb800000-0000-4000-8000-0000000000a1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', '081277770001', '2026-12-11 01:00+00', '2026-12-11 01:15+00',
   false, 'completed', '2026-12-11 01:20+00', null, null, null),
  ('eb800000-0000-4000-8000-0000000000a2', 'c0000000-0000-4000-8000-00000000000b', 'd0000000-0000-4000-8000-000000000003',
   'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', '081277770001', '2026-12-11 01:00+00', '2026-12-11 01:30+00',
   false, 'completed', '2026-12-11 01:40+00', null, null, null),
  ('eb800000-0000-4000-8000-0000000000b1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', '081277770001', '2026-12-12 02:00+00', '2026-12-12 02:15+00',
   false, 'confirmed', null, null, null, null),
  ('eb800000-0000-4000-8000-0000000000b2', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', '081277770001', '2026-12-11 04:00+00', '2026-12-11 04:15+00',
   false, 'checked_in', null, 1, 1, '2026-12-11'),
  ('eb800000-0000-4000-8000-0000000000c1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   'b8000000-0000-4000-8000-000000000002', 'Lain Uji', '081277770002', '2026-12-11 01:00+00', '2026-12-11 01:15+00',
   false, 'completed', '2026-12-11 01:20+00', null, null, null);
insert into public.appointment_notes (appointment_id, complaint)
values ('eb800000-0000-4000-8000-0000000000b1', 'Batuk berdahak'), ('eb800000-0000-4000-8000-0000000000a1', 'Demam');

insert into public.medical_records (id, appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, assessment)
values ('ec800000-0000-4000-8000-000000000001', 'eb800000-0000-4000-8000-0000000000a1', tests.uid('doctor_a'),
  'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', 'dr. Uji Andalas', 'Contoh Klinik Uji Alfa', 'Faringitis');
insert into public.record_addenda (record_id, author_id, body)
values ('ec800000-0000-4000-8000-000000000001', tests.uid('doctor_a'), 'Koreksi dosis');
insert into public.invoices (id, clinic_id, appointment_id, patient_id, patient_name, number, status, method, total, paid_at)
values ('ed800000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a', 'eb800000-0000-4000-8000-0000000000a1',
  'b8000000-0000-4000-8000-000000000001', 'Rahma Hapus Uji', 'INV-20261211-901', 'paid', 'cash', 150000, '2026-12-11 01:30+00');

insert into public.health_profiles (user_id, birth_date, gender, allergies)
values ('b8000000-0000-4000-8000-000000000001', '1990-01-01', 'P', 'Penisilin');
insert into public.favorites (user_id, clinic_id)
values ('b8000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a'),
       ('b8000000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-00000000000a');
insert into public.notifications (user_id, title, body)
values ('b8000000-0000-4000-8000-000000000001', 'Halo', 'Pesan untuk Rahma Hapus Uji'),
       ('b8000000-0000-4000-8000-000000000002', 'Halo', 'Pesan untuk Lain Uji');
insert into public.patient_codes (user_id, code_hash, expires_at)
values ('b8000000-0000-4000-8000-000000000001', 'hash-uji-hapus-1', now() + interval '5 minutes');

-- Ulasan lewat fungsi sebenarnya agar rating klinik dihitung seperti produksi: A = (5 + 3) / 2, B = 4.
select tests.login('b8000000-0000-4000-8000-000000000001');
select lives_ok($$select public.add_review('eb800000-0000-4000-8000-0000000000a1', 5, 'Bagus sekali')$$, 'h1 mengulas klinik A');
select lives_ok($$select public.add_review('eb800000-0000-4000-8000-0000000000a2', 4, 'Baik')$$, 'h1 mengulas klinik B');
select tests.login('b8000000-0000-4000-8000-000000000002');
select lives_ok($$select public.add_review('eb800000-0000-4000-8000-0000000000c1', 3, 'Cukup')$$, 'h2 mengulas klinik A');
select lives_ok($$select public.report('c0000000-0000-4000-8000-00000000000a', null, 'Laporan uji dari h2')$$, 'h2 melapor');
select tests.login('b8000000-0000-4000-8000-000000000001');
select lives_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Laporan uji dari h1')$$, 'h1 melapor');
reset role;
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values (4.0::numeric, 2)$$, 'sebelum: klinik A rata-rata 4.0 dari 2 ulasan');

-- Penolakan -----------------------------------------------------------------------------------------------
select tests.anon();
select throws_ok($$select public.delete_my_account()$$, '42501', null, 'tamu tidak bisa menghapus akun');
reset role;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'forbidden', 'akun klinik ditolak (hubungi admin)');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'forbidden', 'akun dokter ditolak');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'forbidden', 'akun admin ditolak');
select tests.login(tests.uid('clinic_a'));
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'forbidden', 'akun klinik tanpa sesi kuat tetap ditolak');
select tests.login('b8000000-0000-4000-8000-000000000003');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'account_in_use', 'pemilik pengajuan klinik ditolak');
select tests.login('b8000000-0000-4000-8000-000000000004');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'account_in_use', 'dokter yang terhubung ditolak');
reset role;
select is((select count(*)::int from auth.users where id in (
  'b8000000-0000-4000-8000-000000000003', 'b8000000-0000-4000-8000-000000000004', tests.uid('clinic_a'), tests.uid('doctor_a'))),
  4, 'akun yang ditolak tetap ada');
select is((select count(*)::int from public.audit_logs where action = 'account_deleted') - (select n from base_audit), 0,
  'belum ada log penghapusan baru');

-- Penghapusan -----------------------------------------------------------------------------------------------
select tests.login('b8000000-0000-4000-8000-000000000001');
select lives_ok($$select public.delete_my_account()$$, 'pasien menghapus akunnya');
-- Hanya akun sendiri: fungsi tanpa argumen, tidak ada cara menyebut akun lain.
reset role;

select is((select count(*)::int from auth.users where id = 'b8000000-0000-4000-8000-000000000001'), 0, 'akun login hilang');
select is((select count(*)::int from auth.users where email = 'hapus.uji@uji.klinikku.invalid'), 0, 'email bebas dipakai lagi');
select is((select count(*)::int from public.profiles where id = 'b8000000-0000-4000-8000-000000000001'), 0, 'profil hilang');
select is((select count(*)::int from public.health_profiles where user_id = 'b8000000-0000-4000-8000-000000000001'), 0, 'data kesehatan hilang');
select is((select count(*)::int from public.favorites where user_id = 'b8000000-0000-4000-8000-000000000001'), 0, 'favorit hilang');
select is((select count(*)::int from public.notifications where user_id = 'b8000000-0000-4000-8000-000000000001'), 0, 'notifikasi hilang');
select is((select count(*)::int from public.patient_codes where user_id = 'b8000000-0000-4000-8000-000000000001'), 0, 'kode pasien hilang');
select is((select count(*)::int from public.reviews where clinic_id in ('c0000000-0000-4000-8000-00000000000a',
  'c0000000-0000-4000-8000-00000000000b') and body in ('Bagus sekali', 'Baik')), 0, 'ulasan h1 dihapus');
select is((select count(*)::int from public.abuse_reports where reason = 'Laporan uji dari h1'), 0, 'laporan h1 dihapus');
select is((select count(*)::int from public.abuse_reports where reason = 'Laporan uji dari h2'), 1, 'laporan orang lain utuh');

-- Rating klinik dihitung ulang di transaksi yang sama.
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values (3.0::numeric, 1)$$, 'klinik A: tinggal ulasan h2 (3.0 dari 1)');
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000b'$$,
  $$values (0.0::numeric, 0)$$, 'klinik B: tanpa ulasan (0 dari 0)');

-- Janji mendatang batal, slot kosong, antrean diperbarui.
select results_eq(
  $$select status, cancel_reason from public.appointments
    where id in ('eb800000-0000-4000-8000-0000000000b1', 'eb800000-0000-4000-8000-0000000000b2') order by id$$,
  $$values ('cancelled'::text, 'Akun pasien dihapus'::text), ('cancelled', 'Akun pasien dihapus')$$,
  'janji mendatang dibatalkan dengan alasan');
select ok(private.slot_free('d0000000-0000-4000-8000-000000000001', '2026-12-12 02:00+00', '2026-12-12 02:15+00', null),
  'slot janji mendatang kosong lagi');
select results_eq(
  $$select current_no, waiting_nos from public.queue_states
    where doctor_id = 'd0000000-0000-4000-8000-000000000002' and queue_date = '2026-12-11'$$,
  $$values (null::int, '{}'::int[])$$, 'antrean tidak lagi memuat pasien itu');
select results_eq(
  $$select status from public.appointments where id = 'eb800000-0000-4000-8000-0000000000a1'$$,
  $$values ('completed'::text)$$, 'janji selesai tetap selesai');

-- Nama dan telepon pada janji dan tagihan dianonimkan; tidak ada lagi tautan ke akun.
select is_empty(
  $$select id from public.appointments
    where (id::text like 'eb800000-0000-4000-8000-0000000000a%' or id::text like 'eb800000-0000-4000-8000-0000000000b%')
      and (patient_name <> 'Akun dihapus' or patient_phone is not null or patient_id is not null)$$,
  'semua janji h1: nama Akun dihapus, telepon null, tanpa patient_id');
select is((select count(*)::int from public.appointments where patient_name = 'Akun dihapus' and patient_phone is null
  and id::text like 'eb800000-0000-4000-8000-0000000000%' and id not in ('eb800000-0000-4000-8000-0000000000c1')), 4,
  'empat janji h1 dianonimkan');
select results_eq($$select patient_name, patient_id, status, total from public.invoices where id = 'ed800000-0000-4000-8000-000000000001'$$,
  $$values ('Akun dihapus'::text, null::uuid, 'paid'::text, 150000::bigint)$$, 'tagihan dianonimkan, status dan total utuh');
select is((select count(*)::int from public.appointment_notes where complaint is not null
  and appointment_id::text like 'eb800000-0000-4000-8000-0000000000%' and appointment_id <> 'eb800000-0000-4000-8000-0000000000c1'), 0,
  'keluhan pada janji h1 dikosongkan');
select is((select patient_name from public.appointments where id = 'eb800000-0000-4000-8000-0000000000c1'), 'Lain Uji',
  'janji pasien lain tidak tersentuh');
select is((select count(*)::int from public.reviews where body = 'Cukup'), 1, 'ulasan pasien lain utuh');
select is((select count(*)::int from public.favorites where user_id = 'b8000000-0000-4000-8000-000000000002'), 1, 'favorit pasien lain utuh');
select is((select count(*)::int from public.notifications where body like '%Rahma Hapus Uji%'), 0, 'tidak ada notifikasi memuat nama h1');

-- Rekam medis tetap pada dokter penulis dengan nama saat kunjungan; tidak ada orang lain yang bisa membacanya.
select is((select patient_id from public.medical_records where id = 'ec800000-0000-4000-8000-000000000001'), null,
  'rekam medis tanpa patient_id');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select patient_name, assessment from public.medical_records where id = 'ec800000-0000-4000-8000-000000000001'$$,
  $$values ('Rahma Hapus Uji'::text, 'Faringitis'::text)$$, 'dokter penulis masih membaca rekam medis dengan nama saat kunjungan');
select is((select count(*)::int from public.record_addenda where record_id = 'ec800000-0000-4000-8000-000000000001'), 1,
  'dokter penulis masih membaca catatan tambahan');
reset role;
select tests.login(tests.uid('doctor_a2'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 0, 'dokter lain di klinik sama: nol rekam medis');
reset role;
select tests.login(tests.uid('doctor_b'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 0, 'dokter klinik lain: nol rekam medis');
reset role;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 0, 'klinik: nol rekam medis');
reset role;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.medical_records), 0, 'admin: nol rekam medis');
reset role;
select tests.login(tests.uid('patient_b'));
select is((select count(*)::int from public.medical_records), 0, 'pasien lain: nol rekam medis');
reset role;
select tests.anon();
select throws_ok($$select count(*) from public.medical_records$$, '42501', null, 'tamu: tidak ada hak baca rekam medis');
reset role;

-- Audit: satu baris, tanpa data pribadi (tanpa pelaku dan tanpa id akun).
select is((select count(*)::int from public.audit_logs where action = 'account_deleted') - (select n from base_audit), 1,
  'tepat satu log account_deleted baru');
select results_eq($$select action, actor_id, target, target_id, reason from public.audit_logs
  where action = 'account_deleted' order by id desc limit 1$$,
  $$values ('account_deleted'::text, null::uuid, 'account'::text, null::uuid, null::text)$$,
  'log account_deleted tanpa pelaku maupun id akun');
select is_empty($$select id from public.audit_logs where actor_id = 'b8000000-0000-4000-8000-000000000001'
  or target_id = 'b8000000-0000-4000-8000-000000000001'$$, 'tidak ada log yang menyebut id akun itu');

-- Token lama setelah akun dihapus: nol baris dan galat terkendali, bukan galat mentah.
select tests.login('b8000000-0000-4000-8000-000000000001');
select is((select count(*)::int from public.profiles), 0, 'token lama: profil nol baris');
select is((select count(*)::int from public.appointments), 0, 'token lama: janji nol baris');
select is((select count(*)::int from public.notifications), 0, 'token lama: notifikasi nol baris');
select is((select count(*)::int from public.medical_records), 0, 'token lama: rekam medis nol baris');
select is((select count(*)::int from public.invoices), 0, 'token lama: tagihan nol baris');
select is((select private.my_role()), null, 'token lama: peran null');
select is((select count(*)::int from public.my_reviews()), 0, 'token lama: my_reviews kosong');
select throws_ok($$select public.delete_my_account()$$, 'P0001', 'forbidden', 'token lama: hapus akun lagi ditolak terkendali');
select throws_ok($$select public.book('d0000000-0000-4000-8000-000000000001', '2026-12-14 02:00+00', null)$$, 'P0001', 'forbidden',
  'token lama: memesan ditolak');
select throws_ok($$select public.create_patient_code()$$, 'P0001', 'forbidden', 'token lama: kode pasien ditolak');
select throws_ok($$select public.complete_profile('Hantu Uji', '081200009999', true)$$, 'P0001', 'forbidden',
  'token lama: tidak bisa membuat profil kembali');
select throws_ok($$insert into public.health_profiles (user_id, gender) values ('b8000000-0000-4000-8000-000000000001', 'L')$$,
  '42501', null, 'token lama: tidak bisa menulis data kesehatan');
select throws_ok($$insert into public.favorites (user_id, clinic_id)
  values ('b8000000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a')$$, '42501', null,
  'token lama: tidak bisa menambah favorit');
reset role;

-- Daftar ulang dengan email yang sama = akun baru tanpa akses ke data lama.
select tests._user('b8000000-0000-4000-8000-000000000011', 'hapus.uji@uji.klinikku.invalid');
select is((select count(*)::int from auth.users where email = 'hapus.uji@uji.klinikku.invalid'), 1, 'email yang sama bisa mendaftar lagi');
select tests.login('b8000000-0000-4000-8000-000000000011');
select is((select full_name from public.profiles), null, 'akun baru: profil kosong');
select is((select count(*)::int from public.appointments), 0, 'akun baru: tidak melihat janji lama');
select is((select count(*)::int from public.medical_records), 0, 'akun baru: tidak melihat rekam medis lama');
select is((select count(*)::int from public.invoices), 0, 'akun baru: tidak melihat tagihan lama');
select is((select count(*)::int from public.favorites), 0, 'akun baru: tidak punya favorit lama');
select is((select count(*)::int from public.health_profiles), 0, 'akun baru: tidak punya data kesehatan lama');
select is((select count(*)::int from public.my_reviews()), 0, 'akun baru: tidak punya ulasan lama');
reset role;

-- Mengosongkan semua janji sisa agar hitungan berikutnya jelas.
-- Direktori: admin menyembunyikan entri atas permintaan ----------------------------------------------------
create temp table dir (id uuid);
insert into dir select id from public.directory_clinics order by osm_id limit 1;
grant select on dir to anon, authenticated;
select tests.anon();
select is((select count(*)::int from public.directory_clinics where id = (select id from dir)), 1, 'sebelum: entri terlihat tamu');
reset role;
select tests.anon();
select throws_ok($$select public.hide_directory_clinic((select id from dir), 'Permintaan pemilik praktik')$$, '42501', null,
  'tamu tidak bisa menyembunyikan entri');
reset role;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.hide_directory_clinic((select id from dir), 'Permintaan pemilik praktik')$$, 'P0001', 'forbidden',
  'klinik tidak bisa menyembunyikan entri');
reset role;
select tests.login(tests.uid('admin'));
select throws_ok($$select public.hide_directory_clinic((select id from dir), 'Permintaan pemilik praktik')$$, 'P0001', 'forbidden',
  'admin tanpa sesi kuat ditolak');
reset role;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.hide_directory_clinic((select id from dir), 'abc')$$, 'P0001', 'reason_required', 'alasan minimal 5 karakter');
select throws_ok($$select public.hide_directory_clinic(gen_random_uuid(), 'Permintaan pemilik praktik')$$, 'P0001', 'not_found', 'entri tak ada');
select lives_ok($$select public.hide_directory_clinic((select id from dir), 'Permintaan pemilik praktik')$$, 'admin menyembunyikan entri');
select throws_ok($$select public.hide_directory_clinic((select id from dir), 'Permintaan pemilik praktik')$$, 'P0001', 'invalid_transition',
  'tidak bisa disembunyikan dua kali');
select is((select count(*)::int from public.directory_clinics where id = (select id from dir)), 1, 'admin tetap melihat entri tersembunyi');
reset role;
select tests.anon();
select is((select count(*)::int from public.directory_clinics where id = (select id from dir)), 0, 'tamu tidak lagi melihat entri tersembunyi');
reset role;
select tests.login(tests.uid('patient_a'));
select is((select count(*)::int from public.directory_clinics where id = (select id from dir)), 0, 'pasien tidak lagi melihat entri tersembunyi');
reset role;
select is((select count(*)::int from public.audit_logs where action = 'directory_hidden'
  and target_id = (select id from dir)), 1, 'satu log directory_hidden');

-- start_clinic tidak bisa mengklaim entri tersembunyi (galat sama dengan entri tak ada).
select tests._user('b8000000-0000-4000-8000-000000000021', 'pemohon2.uji@uji.klinikku.invalid');
select tests.login('b8000000-0000-4000-8000-000000000021', 'aal2', '{password,totp}');
select throws_ok($$select public.start_clinic((select id from dir))$$, 'P0001', 'not_found',
  'entri direktori tersembunyi tidak bisa diklaim');
select throws_ok($$select public.start_clinic(gen_random_uuid())$$, 'P0001', 'not_found', 'entri tak ada: galat sama');
reset role;

select * from finish();
rollback;
