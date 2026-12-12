begin;
select plan(209);

-- Kamis 10 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-10 03:00:00+00');

-- Persiapan ------------------------------------------------------------------------------------------
-- Nilai yang dibawa antartes (id klinik, kode undangan). Bisa dibaca/ditulis peran API dalam transaksi ini saja.
create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.v(p_k text) returns text language sql stable as $$ select v from vals where k = p_k $$;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;

-- Penghitung log: mark() sebelum memanggil fungsi admin, delta() sesudahnya (jalankan sebagai postgres).
create temp table audit_mark (n int);
insert into audit_mark values (0);
create function pg_temp.mark() returns void language sql as
  $$ update audit_mark set n = (select count(*) from public.audit_logs) $$;
create function pg_temp.delta() returns int language sql as
  $$ select (select count(*)::int from public.audit_logs) - (select n from audit_mark) $$;

-- Akun baru: dua pemohon klinik, satu pasien lengkap, dua calon dokter.
select tests._user('b6000000-0000-4000-8000-000000000001', 'pemohon1@uji.klinikku.invalid');
select tests._user('b6000000-0000-4000-8000-000000000002', 'pemohon2@uji.klinikku.invalid');
select tests._user('b6000000-0000-4000-8000-000000000003', 'pasien3@uji.klinikku.invalid');
select tests._user('b6000000-0000-4000-8000-000000000004', 'dokterbaru@uji.klinikku.invalid');
select tests._user('b6000000-0000-4000-8000-000000000005', 'dokterlain@uji.klinikku.invalid');
select tests._user('b6000000-0000-4000-8000-000000000006', 'pasienbaru@uji.klinikku.invalid');
update public.profiles set full_name = 'Uji Pasien Tiga', phone = '081200000099', consent_at = now()
where id = 'b6000000-0000-4000-8000-000000000003';
insert into vals values
  ('p1', 'b6000000-0000-4000-8000-000000000001'), ('p2', 'b6000000-0000-4000-8000-000000000002'),
  ('pasien', 'b6000000-0000-4000-8000-000000000003'), ('dok', 'b6000000-0000-4000-8000-000000000004'),
  ('lain', 'b6000000-0000-4000-8000-000000000005'), ('dir', 'e6000000-0000-4000-8000-000000000001');
insert into vals values ('pasienbaru', 'b6000000-0000-4000-8000-000000000006');
insert into public.directory_clinics (id, osm_id, name, lat, lng, district)
values ('e6000000-0000-4000-8000-000000000001', 960000001, 'Contoh Direktori Uji Klaim', 3.6, 98.7, 'Medan Kota');

-- Hak dasar ------------------------------------------------------------------------------------------
select ok(not has_sequence_privilege('authenticated', 'public.invite_attempts_id_seq', 'USAGE'),
  'sequence baru tidak terbuka untuk authenticated');
select ok(not has_table_privilege('authenticated', 'public.doctor_invites', 'SELECT'),
  'doctor_invites (berisi hash kode) tidak bisa dibaca lewat API');
select ok(not has_table_privilege('authenticated', 'public.clinic_checks', 'INSERT'),
  'clinic_checks tidak bisa ditulis langsung');
select ok(not has_table_privilege('authenticated', 'public.clinic_changes', 'INSERT'),
  'clinic_changes tidak bisa ditulis langsung');

-- start_clinic ---------------------------------------------------------------------------------------
select tests.login(pg_temp.id('p1'), 'aal1', '{password}');
select throws_ok($$select public.start_clinic(null)$$, 'P0001', 'forbidden', 'start_clinic tanpa authenticator ditolak');
select tests.login(pg_temp.id('p1'), 'aal2', '{otp,totp}');
select throws_ok($$select public.start_clinic(null)$$, 'P0001', 'forbidden',
  'start_clinic lewat kode email + authenticator ditolak');
select tests.login(pg_temp.id('pasien'), 'aal2', '{password,totp}');
select throws_ok($$select public.start_clinic(null)$$, 'P0001', 'account_in_use',
  'akun yang pernah membuat profil pasien tidak bisa mendaftarkan klinik');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.start_clinic(null)$$, 'P0001', 'account_in_use', 'akun dokter tidak bisa mendaftarkan klinik');

select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'c1', public.start_clinic(pg_temp.id('dir'))::text$$,
  'pemohon memulai draf dari entri direktori');
select results_eq($$select name, district::text, status from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('Contoh Direktori Uji Klaim'::text, 'Medan Kota'::text, 'draft'::text)$$,
  'draf terisi nama dan kecamatan dari direktori dan terbaca pemohon');
select is((select role from public.profiles where id = auth.uid()), 'user', 'pemohon tetap user selama belum disetujui');
select throws_ok($$select public.complete_profile('Uji Pemohon', '081200000101', true)$$, 'P0001', 'account_in_use',
  'pemohon yang punya draf klinik tidak bisa membuat profil pasien');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.complete_profile('Uji Klinik', '081200000011', true)$$, 'P0001', 'account_in_use',
  'akun klinik approved tidak bisa membuat profil pasien');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select throws_ok($$select public.complete_profile('Uji Klinik', '081200000011', true)$$, 'P0001', 'account_in_use',
  'akun klinik pada sesi lemah juga ditolak');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.complete_profile('Uji Dokter', '081200000021', true)$$, 'P0001', 'account_in_use',
  'akun dokter tidak bisa membuat profil pasien');
select tests.login(pg_temp.id('pasienbaru'));
select lives_ok($$select public.complete_profile('Uji Pasien Baru', '081200000106', true)$$,
  'pasien biasa tetap bisa melengkapi profil');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select id from public.profiles where id in (pg_temp.id('pasienbaru'), pg_temp.id('pasien'))$$,
  'admin tetap tidak membaca profil pasien');
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select is(public.start_clinic(null), pg_temp.id('c1'), 'start_clinic kedua mengembalikan draf yang sama');
select is(public.my_clinic_id(), pg_temp.id('c1'), 'my_clinic_id menemukan draf pemohon');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'incomplete', 'draf kosong tidak bisa diajukan');

-- save_clinic_draft: validasi -----------------------------------------------------------------------
select throws_ok($$select public.save_clinic_draft('{"nib":"12345"}')$$, 'P0001', 'invalid_nib',
  'NIB bukan 13 angka ditolak');
select throws_ok($$select public.save_clinic_draft('{"nib":"12345678901ab"}')$$, 'P0001', 'invalid_nib',
  'NIB berhuruf ditolak');
select throws_ok($$select public.save_clinic_draft('{"status":"approved"}')$$, 'P0001', 'invalid_payload',
  'kolom tak dikenal ditolak');
select throws_ok($$select public.save_clinic_draft('{"district":"Binjai Kota"}')$$, 'P0001', 'invalid_district',
  'kecamatan di luar Medan ditolak');
select throws_ok($$select public.save_clinic_draft('{"license_expires_on":"31-12-2027"}')$$, 'P0001', 'invalid_date',
  'tanggal tidak sah ditolak');
select throws_ok($$select public.save_clinic_draft('{"kind":"rumah sakit"}')$$, 'P0001', 'invalid_kind',
  'jenis klinik tidak sah ditolak');

-- Tiga langkah, masing-masing tersimpan sebagai draf
select lives_ok($$select public.save_clinic_draft('{"name":" Klinik  Uji Pemohon ","kind":"pratama",
  "address":"Jl. Uji Pemohon No. 5","district":"Medan Kota","phone":"061-555-0101"}')$$, 'langkah 1 tersimpan');
select lives_ok($$select public.save_clinic_draft('{"license_no":"UJI/IZIN/P1","license_expires_on":"2027-12-31",
  "pj_name":"dr. Uji PJ Pemohon","pj_sip":"UJI/SIP/P1","pj_sip_expires_on":"2027-06-30"}')$$,
  'langkah 2 tanpa NIB tersimpan');
select lives_ok($$select public.save_clinic_draft('{"contact_name":"Uji Kontak","contact_phone":"0812 0000 0101"}')$$,
  'langkah 3 tanpa pernyataan tersimpan');
select results_eq(
  $$select c.name, c.phone, l.contact_phone, l.declared_at is null
    from public.clinics c join public.clinic_licenses l on l.clinic_id = c.id where c.id = pg_temp.id('c1')$$,
  $$values ('Klinik Uji Pemohon'::text, '0615550101'::text, '081200000101'::text, true)$$,
  'isian dirapikan dan terbaca pemohon');

-- submit_clinic: syarat
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'invalid_nib', 'NIB kosong gagal saat diajukan');
select lives_ok($$select public.save_clinic_draft('{"nib":"9000000000101"}')$$, 'NIB disimpan');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'declaration_required', 'pernyataan kosong gagal');
select lives_ok($$select public.save_clinic_draft('{"declared":true,"license_expires_on":"2026-12-09"}')$$,
  'pernyataan dicentang');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'license_expired', 'izin kedaluwarsa gagal');
select lives_ok($$select public.save_clinic_draft('{"license_expires_on":"2027-12-31","pj_sip_expires_on":"2026-12-09"}')$$,
  'masa SIP kedaluwarsa disimpan');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'sip_expired', 'SIP penanggung jawab kedaluwarsa gagal');
select lives_ok($$select public.save_clinic_draft('{"pj_sip_expires_on":"2027-06-30","license_no":" Uji / Izin / a "}')$$,
  'nomor izin milik klinik lain disimpan di draf');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'license_in_use',
  'nomor izin klinik approved lain ditolak tanpa peduli spasi dan huruf besar-kecil');
select lives_ok($$select public.save_clinic_draft('{"license_no":"UJI/IZIN/P1","nib":"9000 0000 00001"}')$$,
  'NIB milik klinik lain (berspasi) disimpan di draf');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'nib_in_use', 'NIB klinik approved lain ditolak');
select lives_ok($$select public.save_clinic_draft('{"nib":"9000000000101"}')$$, 'NIB sendiri dipulihkan');

-- Jalan pintas lewat tabel ditolak
select throws_ok($$update public.clinics set status = 'approved' where id = pg_temp.id('c1')$$, '42501', null,
  'pemohon tidak bisa mengubah status langsung');
select throws_ok($$update public.clinic_licenses set nib = '9000000000999'$$, '42501', null,
  'pemohon tidak bisa mengubah data izin langsung');
select throws_ok($$insert into public.clinic_checks (clinic_id, license_ok, nib_ok, sip_ok, phone_ok, phone_source, admin_id)
  values (pg_temp.id('c1'), true, true, true, true, 'diri sendiri', auth.uid())$$, '42501', null,
  'pemohon tidak bisa mengisi pemeriksaan admin');
select throws_ok($$update public.profiles set role = 'clinic' where id = auth.uid()$$, '42501', null,
  'pemohon tidak bisa mengubah perannya');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"sendiri"}')$$, 'P0001', 'forbidden',
  'pemohon tidak bisa menyetujui dirinya');

select lives_ok($$select public.submit_clinic()$$, 'draf lengkap diajukan');
select is((select status from public.clinics where id = pg_temp.id('c1')), 'submitted', 'status menjadi submitted');
select throws_ok($$select public.save_clinic_draft('{"name":"Klinik Ganti"}')$$, 'P0001', 'invalid_transition',
  'klinik submitted tidak bisa diubah sebagai draf');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'invalid_transition', 'tidak bisa diajukan dua kali');

-- Siapa yang membaca data izin pengajuan -------------------------------------------------------------
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select results_eq(
  $$select l.contact_name, l.contact_phone, l.nib, c.name from public.clinic_licenses l
    join public.clinics c on c.id = l.clinic_id where l.clinic_id = pg_temp.id('c1')$$,
  $$values ('Uji Kontak'::text, '081200000101'::text, '9000000000101'::text, 'Klinik Uji Pemohon'::text)$$,
  'admin membaca data izin dan kontak pengajuan');
select is_empty($$select id from public.profiles where id = pg_temp.id('p1')$$,
  'admin tidak membaca profil pemohon (masih user)');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select clinic_id from public.clinic_licenses where clinic_id = pg_temp.id('c1')$$,
  'klinik B tidak membaca data izin pengajuan');
select is_empty($$select id from public.clinics where id = pg_temp.id('c1')$$, 'klinik B tidak membaca klinik submitted');
select tests.anon();
select is_empty($$select id from public.clinics where id = pg_temp.id('c1')$$, 'tamu tidak membaca klinik submitted');
select throws_ok($$select contact_phone from public.clinic_licenses$$, '42501', null, 'tamu tidak membaca data izin');
reset role;

-- Perlu perbaikan -> diajukan ulang -------------------------------------------------------------------
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'needs_revision', '   ', null)$$, 'P0001',
  'reason_required', 'perlu perbaikan tanpa alasan ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'rejected', null, null)$$, 'P0001',
  'reason_required', 'tolak tanpa alasan ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'suspended', 'x', null)$$, 'P0001',
  'invalid_decision', 'keputusan tak dikenal ditolak');
select throws_ok($$select public.suspend_clinic(pg_temp.id('c1'), 'Uji')$$, 'P0001', 'invalid_transition',
  'klinik submitted tidak bisa dibekukan');
select throws_ok($$select public.reactivate_clinic(pg_temp.id('c1'), null)$$, 'P0001', 'invalid_transition',
  'klinik submitted tidak bisa diaktifkan kembali');
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_clinic(pg_temp.id('c1'), 'needs_revision', 'Nomor izin tidak terbaca', null)$$,
  'admin meminta perbaikan');
reset role;
select is(pg_temp.delta(), 1, 'decide_clinic menulis tepat satu log');

select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select results_eq($$select status, status_reason from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('needs_revision'::text, 'Nomor izin tidak terbaca'::text)$$, 'pemohon membaca alasan perbaikan');
select lives_ok($$select public.save_clinic_draft('{"license_no":"UJI/IZIN/P1-REV"}')$$, 'pemohon memperbaiki draf');
select lives_ok($$select public.submit_clinic()$$, 'pemohon mengajukan ulang');

-- Persetujuan ----------------------------------------------------------------------------------------
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":false,"phone_source":"Google Maps"}')$$,
  'P0001', 'checks_incomplete', 'telepon belum dicek: setuju ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":false,"sip_ok":true,"phone_ok":true,"phone_source":"Google Maps"}')$$,
  'P0001', 'checks_incomplete', 'NIB belum dicek: setuju ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"  "}')$$,
  'P0001', 'checks_incomplete', 'sumber nomor telepon kosong: setuju ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":"true","nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Google Maps"}')$$,
  'P0001', 'checks_incomplete', 'centang harus boolean true');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null, null)$$,
  'P0001', 'checks_incomplete', 'tanpa pemeriksaan: setuju ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":12345678901}')$$,
  'P0001', 'checks_incomplete', 'sumber telepon berupa angka JSON ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"  G  Maps "}')$$,
  'P0001', 'checks_incomplete', 'sumber telepon kurang dari 8 karakter ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Ditelepon ke 061-555-0101"}')$$,
  'P0001', 'checks_incomplete', 'sumber telepon sama dengan telepon kantor di formulir ditolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"+62 812-0000-0101"}')$$,
  'P0001', 'checks_incomplete', 'sumber telepon sama dengan HP kontak di formulir (format +62) ditolak');
reset role;
select tests.set_clock('2027-07-01 03:00:00+00');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Telepon dari Google Maps"}')$$,
  'P0001', 'sip_expired', 'SIP penanggung jawab yang lewat saat diputus: setuju ditolak');
reset role;
select tests.set_clock('2028-01-01 03:00:00+00');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Telepon dari Google Maps"}')$$,
  'P0001', 'license_expired', 'izin yang lewat saat diputus: setuju ditolak');
reset role;
select tests.set_clock('2026-12-10 03:00:00+00');
update public.profiles set consent_at = now() where id = pg_temp.id('p1');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Telepon dari Google Maps"}')$$,
  'P0001', 'account_in_use', 'pemilik yang punya profil pasien tidak bisa disetujui sebagai klinik');
reset role;
update public.profiles set consent_at = null where id = pg_temp.id('p1');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
reset role;
update public.clinics set status_reason = 'alasan lama' where id = pg_temp.id('c1');
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_clinic(pg_temp.id('c1'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Telepon dari Google Maps"}')$$,
  'admin menyetujui dengan empat pemeriksaan');
reset role;
select is(pg_temp.delta(), 1, 'persetujuan menulis tepat satu log');
select results_eq($$select status, status_reason from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('approved'::text, null::text)$$, 'klinik approved dan alasan lama dihapus');
select is((select role from public.profiles where id = pg_temp.id('p1')), 'clinic', 'pemohon menjadi klinik setelah disetujui');
select results_eq($$select phone_source, admin_id from public.clinic_checks where clinic_id = pg_temp.id('c1')$$,
  $$values ('Telepon dari Google Maps'::text, tests.uid('admin'))$$, 'pemeriksaan admin tersimpan');
select is((select claimed_by from public.directory_clinics where id = pg_temp.id('dir')), pg_temp.id('c1'),
  'entri direktori diklaim klinik');
select tests.anon();
select is_empty($$select id from public.directory_clinics where id = pg_temp.id('dir')$$,
  'entri direktori hilang dari tamu setelah disetujui');
select results_eq($$select name, status_reason from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('Klinik Uji Pemohon'::text, null::text)$$, 'tamu membaca klinik yang disetujui');
reset role;

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c1'), 'rejected', 'x', null)$$, 'P0001', 'invalid_transition',
  'klinik approved tidak bisa diputus ulang');
select throws_ok($$select public.reactivate_clinic(pg_temp.id('c1'), null)$$, 'P0001', 'invalid_transition',
  'klinik approved tidak bisa diaktifkan kembali');
select throws_ok($$select public.suspend_clinic(pg_temp.id('c1'), ' ')$$, 'P0001', 'reason_required',
  'bekukan tanpa alasan ditolak');

-- Bekukan dan aktifkan kembali -----------------------------------------------------------------------
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.suspend_clinic(pg_temp.id('c1'), 'Laporan pengguna sedang diperiksa')$$, 'admin membekukan');
reset role;
select is(pg_temp.delta(), 1, 'suspend_clinic menulis tepat satu log');
select tests.anon();
select is_empty($$select id from public.clinics where id = pg_temp.id('c1')$$, 'klinik dibekukan hilang dari tamu');
reset role;
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select results_eq($$select status, status_reason from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('suspended'::text, 'Laporan pengguna sedang diperiksa'::text)$$, 'klinik membaca alasan pembekuan');
select throws_ok($$select public.reactivate_clinic(pg_temp.id('c1'), null)$$, 'P0001', 'forbidden',
  'klinik tidak bisa mengaktifkan dirinya');
select throws_ok($$select public.request_clinic_change('{"name":"Klinik Beku"}')$$, 'P0001', 'forbidden',
  'klinik dibekukan tidak bisa mengusulkan perubahan');
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.reactivate_clinic(pg_temp.id('c1'), 'Sudah diklarifikasi')$$, 'admin mengaktifkan kembali');
reset role;
select is(pg_temp.delta(), 1, 'reactivate_clinic menulis tepat satu log');
select tests.anon();
select results_eq($$select status, status_reason from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('approved'::text, null::text)$$, 'alasan pembekuan tidak tersisa untuk tamu');
reset role;

-- Penolakan bersifat akhir ----------------------------------------------------------------------------
select tests.login(pg_temp.id('p2'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'c2', public.start_clinic(null)::text$$, 'pemohon kedua memulai tanpa direktori');
select lives_ok($$select public.save_clinic_draft(jsonb_build_object(
  'name', 'Klinik Uji Kedua', 'kind', 'utama', 'address', 'Jl. Uji Kedua No. 2', 'district', 'Medan Johor',
  'phone', '0615550102', 'license_no', 'UJI/IZIN/P2', 'license_expires_on', '2027-12-31', 'nib', '9000000000102',
  'pj_name', 'dr. Uji PJ Kedua', 'pj_sip', 'UJI/SIP/P2', 'pj_sip_expires_on', '2027-12-31',
  'contact_name', 'Uji Kontak Dua', 'contact_phone', '081200000102', 'declared', true))$$, 'draf kedua lengkap');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select id from public.clinics where id = pg_temp.id('c2')$$, 'admin tidak membaca draf yang belum diajukan');
select throws_ok($$select public.decide_clinic(pg_temp.id('c2'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Google Maps"}')$$,
  'P0001', 'invalid_transition', 'draf tidak bisa langsung disetujui');
select throws_ok($$select public.suspend_clinic(pg_temp.id('c2'), 'x')$$, 'P0001', 'invalid_transition',
  'draf tidak bisa dibekukan');
select tests.login(pg_temp.id('p2'), 'aal2', '{password,totp}');
select lives_ok($$select public.submit_clinic()$$, 'pemohon kedua mengajukan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_clinic(pg_temp.id('c2'), 'rejected', 'Data tidak dapat diverifikasi', null)$$,
  'admin menolak');
select throws_ok($$select public.decide_clinic(pg_temp.id('c2'), 'approved', null,
  '{"license_ok":true,"nib_ok":true,"sip_ok":true,"phone_ok":true,"phone_source":"Google Maps"}')$$,
  'P0001', 'invalid_transition', 'klinik ditolak tidak bisa disetujui');
select tests.login(pg_temp.id('p2'), 'aal2', '{password,totp}');
select throws_ok($$select public.submit_clinic()$$, 'P0001', 'invalid_transition', 'klinik ditolak tidak bisa diajukan lagi');
select throws_ok($$select public.save_clinic_draft('{"name":"Klinik Lagi"}')$$, 'P0001', 'invalid_transition',
  'klinik ditolak tidak bisa diubah');
select results_eq($$select status, status_reason from public.clinics where id = pg_temp.id('c2')$$,
  $$values ('rejected'::text, 'Data tidak dapat diverifikasi'::text)$$, 'pemohon membaca alasan penolakan');
select is((select role from public.profiles where id = auth.uid()), 'user', 'pemohon ditolak tetap user');

-- Usulan perubahan ------------------------------------------------------------------------------------
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select throws_ok($$select public.save_clinic_draft('{"name":"Klinik Ganti"}')$$, 'P0001', 'invalid_transition',
  'klinik approved tidak memakai draf');
select throws_ok($$select public.request_clinic_change('{"rating_avg":5}')$$, 'P0001', 'invalid_payload',
  'usulan dengan kolom tak dikenal ditolak');
select throws_ok($$select public.request_clinic_change('{"nib":"123"}')$$, 'P0001', 'invalid_nib',
  'usulan NIB tidak sah ditolak');
select lives_ok($$insert into vals select 'chg1', public.request_clinic_change(
  '{"name":"Klinik Uji Pemohon Baru","address":"Jl. Uji Baru No. 9"}')::text$$, 'klinik mengusulkan ganti nama dan alamat');
select throws_ok($$select public.request_clinic_change('{"name":"Klinik Lagi"}')$$, 'P0001', 'change_pending',
  'hanya satu usulan menunggu');
select results_eq($$select name, address from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('Klinik Uji Pemohon'::text, 'Jl. Uji Pemohon No. 5'::text)$$, 'usulan tidak mengubah clinics sebelum disetujui');
select results_eq($$select status, payload ->> 'name' from public.clinic_changes where id = pg_temp.id('chg1')$$,
  $$values ('pending'::text, 'Klinik Uji Pemohon Baru'::text)$$, 'klinik membaca usulannya');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.clinic_changes$$, 'klinik lain tidak membaca usulan');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg1'), false, '')$$, 'P0001', 'reason_required',
  'tolak usulan tanpa alasan ditolak');
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_clinic_change(pg_temp.id('chg1'), true, null)$$, 'admin menyetujui usulan');
reset role;
select is(pg_temp.delta(), 1, 'decide_clinic_change menulis tepat satu log');
select results_eq($$select name, address from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('Klinik Uji Pemohon Baru'::text, 'Jl. Uji Baru No. 9'::text)$$, 'usulan disetujui mengubah clinics');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg1'), true, null)$$, 'P0001', 'invalid_transition',
  'usulan yang sudah diputus tidak bisa diputus lagi');

select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'chg2', public.request_clinic_change('{"license_no":"uji/izin/b"}')::text$$,
  'klinik mengusulkan nomor izin milik klinik B');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg2'), true, null)$$, 'P0001', 'license_in_use',
  'usulan nomor izin yang dipakai klinik lain tidak bisa disetujui');
select lives_ok($$select public.decide_clinic_change(pg_temp.id('chg2'), false, 'Nomor izin milik klinik lain')$$,
  'admin menolak usulan beralasan');
select is((select license_no from public.clinic_licenses where clinic_id = pg_temp.id('c1')), 'UJI/IZIN/P1-REV',
  'usulan ditolak tidak mengubah izin');

-- Telepon kantor dan koordinat hanya lewat usulan
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select throws_ok($$update public.clinics set phone = '0619990000' where id = pg_temp.id('c1')$$, '42501', null,
  'klinik approved tidak mengubah telepon kantor langsung');
select throws_ok($$update public.clinics set lat = 3.61 where id = pg_temp.id('c1')$$, '42501', null,
  'klinik approved tidak mengubah lintang langsung');
select throws_ok($$update public.clinics set lng = 98.68 where id = pg_temp.id('c1')$$, '42501', null,
  'klinik approved tidak mengubah bujur langsung');
select isnt_empty($$update public.clinics set description = 'Buka setiap hari' where id = pg_temp.id('c1') returning id$$,
  'deskripsi tetap bebas diubah');
select throws_ok($$select public.request_clinic_change('{"phone":"12ab"}')$$, 'P0001', 'invalid_phone',
  'usulan telepon tidak sah ditolak');
select throws_ok($$select public.request_clinic_change('{"lat":"3.61"}')$$, 'P0001', 'invalid_location',
  'usulan koordinat berupa teks ditolak');
select throws_ok($$select public.request_clinic_change('{"lat":91}')$$, 'P0001', 'invalid_location',
  'usulan lintang di luar rentang ditolak');
select throws_ok($$select public.request_clinic_change('{"license_expires_on":"2026-12-09"}')$$, 'P0001',
  'license_expired', 'usulan masa izin yang sudah lewat ditolak');
select throws_ok($$select public.request_clinic_change('{"pj_sip_expires_on":"2026-12-01"}')$$, 'P0001',
  'sip_expired', 'usulan masa SIP yang sudah lewat ditolak');
select lives_ok($$insert into vals select 'chg3', public.request_clinic_change(
  '{"phone":"061-999-0000","lat":3.61,"lng":98.68}')::text$$, 'klinik mengusulkan telepon dan koordinat baru');
select tests.anon();
select results_eq($$select phone, lat, lng from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('0615550101'::text, 3.6::double precision, 98.7::double precision)$$,
  'telepon dan koordinat lama tetap tampil sebelum disetujui');
reset role;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_clinic_change(pg_temp.id('chg3'), true, null)$$, 'admin menyetujui telepon baru');
select tests.anon();
select results_eq($$select phone, lat, lng from public.clinics where id = pg_temp.id('c1')$$,
  $$values ('0619990000'::text, 3.61::double precision, 98.68::double precision)$$,
  'telepon dan koordinat berubah setelah disetujui');
reset role;

-- Masa berlaku dicek ulang saat usulan diputus
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'chg4', public.request_clinic_change(
  '{"license_expires_on":"2027-01-31"}')::text$$, 'klinik mengusulkan masa izin baru');
reset role;
select tests.set_clock('2027-02-01 03:00:00+00');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg4'), true, null)$$, 'P0001', 'license_expired',
  'usulan masa izin yang sudah lewat saat diputus tidak bisa disetujui');
reset role;
update public.clinic_licenses set pj_sip_expires_on = '2027-01-31' where clinic_id = pg_temp.id('c1');
select tests.set_clock('2026-12-10 03:00:00+00');
select tests.login(pg_temp.id('p1'), 'aal2', '{password,totp}');
select throws_ok($$select public.request_clinic_change('{"name":"Klinik Lain"}')$$, 'P0001', 'change_pending',
  'usulan lain menunggu');
reset role;
select tests.set_clock('2027-02-01 03:00:00+00');
update public.clinic_changes set payload = '{"name":"Klinik Uji Pemohon Baru Lagi"}' where id = pg_temp.id('chg4');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg4'), true, null)$$, 'P0001', 'sip_expired',
  'usulan tidak bisa disetujui bila SIP penanggung jawab sudah lewat');
select lives_ok($$select public.decide_clinic_change(pg_temp.id('chg4'), false, 'Perpanjang SIP lebih dulu')$$,
  'admin menolak usulan beralasan');
reset role;
update public.clinic_licenses set pj_sip_expires_on = '2027-06-30' where clinic_id = pg_temp.id('c1');
select tests.set_clock('2026-12-10 03:00:00+00');

-- Dokter: tambah, undang, terima ----------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_doctor(jsonb_build_object('name', 'dr. Uji Baru',
  'specialty_id', (select id from public.specialties where name = 'Umum'), 'email', 'dokterbaru@uji.klinikku.invalid',
  'sip', 'UJI/SIP/BARU', 'sip_expires_on', '2026-12-09'))$$, 'P0001', 'sip_expired', 'SIP dokter kedaluwarsa ditolak');
select throws_ok($$select public.add_doctor(jsonb_build_object('name', 'dr. Uji Baru',
  'specialty_id', (select id from public.specialties where name = 'Umum'), 'email', 'bukan-email',
  'sip', 'UJI/SIP/BARU', 'sip_expires_on', '2027-12-31'))$$, 'P0001', 'invalid_email', 'email dokter tidak sah ditolak');
select lives_ok($$insert into vals select 'd1', public.add_doctor(jsonb_build_object('name', 'dr. Uji Baru',
  'specialty_id', (select id from public.specialties where name = 'Umum'), 'fee', 100000, 'slot_minutes', 20,
  'email', 'DokterBaru@uji.klinikku.invalid', 'sip', 'UJI/SIP/BARU', 'sip_expires_on', '2027-12-31'))::text$$,
  'klinik A menambah dokter');
select is((select status from public.doctors where id = pg_temp.id('d1')), 'pending', 'dokter baru menunggu pemeriksaan');
select tests.login(pg_temp.id('p2'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_doctor('{"name":"dr. Uji Liar"}')$$, 'P0001', 'forbidden',
  'klinik yang tidak approved tidak bisa menambah dokter');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_doctor_invite(pg_temp.id('d1'))$$, 'P0001', 'forbidden',
  'klinik B tidak bisa mengundang dokter klinik A');
select throws_ok($$select public.update_doctor(pg_temp.id('d1'), '{"fee":1}')$$, 'P0001', 'forbidden',
  'klinik B tidak bisa mengubah dokter klinik A');
select throws_ok($$select public.set_doctor_active(pg_temp.id('d1'), false)$$, 'P0001', 'forbidden',
  'klinik B tidak bisa menonaktifkan dokter klinik A');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'code0', public.create_doctor_invite(pg_temp.id('d1'))$$, 'kode pertama dibuat');
select lives_ok($$insert into vals select 'code1', public.create_doctor_invite(pg_temp.id('d1'))$$, 'kode baru menggantikan');
select matches(pg_temp.v('code1'), '^[ABCDEFGHJKMNPQRSTUVWXYZ2-9]{8}$', 'kode 8 karakter dari alfabet tanpa huruf mirip');
select throws_ok($$select id from public.doctor_invites$$, '42501', null, 'klinik tidak membaca tabel undangan');
reset role;
select is((select count(*)::int from public.doctor_invites where doctor_id = pg_temp.id('d1')), 1,
  'hanya satu undangan aktif per dokter');
select ok(not exists (select 1 from public.doctor_invites where code_hash like '%' || pg_temp.v('code1') || '%')
  and exists (select 1 from public.doctor_invites
              where code_hash = encode(extensions.digest(pg_temp.v('code1'), 'sha256'), 'hex')),
  'kode disimpan hanya sebagai hash sha256');

select tests.login(pg_temp.id('dok'), 'aal1', '{password}');
select throws_ok($$select public.accept_doctor_invite(pg_temp.v('code1'))$$, 'P0001', 'forbidden',
  'menerima undangan butuh sesi kuat');
select tests.login(pg_temp.id('lain'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite(pg_temp.v('code1')), 'invite_invalid', 'email berbeda: invite_invalid');
select tests.login(pg_temp.id('dok'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite('ZZZZ2222'), 'invite_invalid', 'kode salah: invite_invalid');
select is(public.accept_doctor_invite(pg_temp.v('code0')), 'invite_invalid', 'kode lama yang diganti: invite_invalid');
reset role;
select tests.set_clock('2026-12-17 03:00:01+00');
select tests.login(pg_temp.id('dok'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite(pg_temp.v('code1')), 'invite_invalid', 'lewat 7 hari: invite_invalid');
reset role;
select tests.set_clock('2026-12-10 03:00:00+00');
select tests.login(pg_temp.id('pasien'), 'aal2', '{password,totp}');
select throws_ok($$select public.accept_doctor_invite(pg_temp.v('code1'))$$, 'P0001', 'account_in_use',
  'akun pasien tidak bisa menjadi dokter');
select tests.login(pg_temp.id('dok'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite(' ' || lower(pg_temp.v('code1')) || ' '), 'accepted',
  'email sama dan kode benar (huruf kecil, berspasi): diterima');
reset role;
select results_eq($$select d.user_id, p.role from public.doctors d join public.profiles p on p.id = d.user_id
  where d.id = pg_temp.id('d1')$$, $$values (pg_temp.id('dok'), 'doctor'::text)$$, 'akun terhubung dan menjadi dokter');

-- Kode yang sudah dipakai tidak bisa dipakai lagi (akun dikembalikan seolah belum terhubung).
update public.doctors set user_id = null where id = pg_temp.id('d1');
update public.profiles set role = 'user' where id = pg_temp.id('dok');
select tests.login(pg_temp.id('dok'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite(pg_temp.v('code1')), 'invite_invalid', 'kode sudah dipakai: invite_invalid');
reset role;
update public.doctors set user_id = pg_temp.id('dok') where id = pg_temp.id('d1');
update public.profiles set role = 'doctor' where id = pg_temp.id('dok');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_doctor_invite(pg_temp.id('d1'))$$, 'P0001', 'doctor_linked',
  'dokter yang sudah terhubung tidak diundang lagi');

-- Batas percobaan: 5 kode salah per jam per akun
select tests.login(pg_temp.id('lain'), 'aal2', '{password,totp}');
select is((select count(*)::int from generate_series(1, 4) g
           where public.accept_doctor_invite('AAAA2222') = 'invite_invalid'), 4, 'empat percobaan salah berikutnya tercatat');
select throws_ok($$select public.accept_doctor_invite('AAAA3333')$$, 'P0001', 'too_many_attempts',
  'percobaan keenam dalam satu jam dikunci');
reset role;
select tests.set_clock('2026-12-10 04:00:01+00');
select tests.login(pg_temp.id('lain'), 'aal2', '{password,totp}');
select is(public.accept_doctor_invite('AAAA3333'), 'invite_invalid', 'kunci lepas setelah satu jam');
reset role;
select tests.set_clock('2026-12-10 03:00:00+00');

-- Pemeriksaan dokter oleh admin ------------------------------------------------------------------------
select tests.anon();
select is_empty($$select id from public.doctors where id = pg_temp.id('d1')$$, 'dokter pending tidak tampil untuk tamu');
reset role;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select results_eq($$select email, sip from public.doctor_licenses where doctor_id = pg_temp.id('d1')$$,
  $$values ('dokterbaru@uji.klinikku.invalid'::text, 'UJI/SIP/BARU'::text)$$, 'admin membaca SIP dokter baru');
select throws_ok($$select public.decide_doctor(pg_temp.id('d1'), false, ' ')$$, 'P0001', 'reason_required',
  'tolak dokter tanpa alasan ditolak');
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'admin menyetujui dokter');
reset role;
select is(pg_temp.delta(), 1, 'decide_doctor menulis tepat satu log');
select tests.anon();
select isnt_empty($$select id from public.doctors where id = pg_temp.id('d1')$$, 'dokter tampil setelah disetujui');
reset role;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'P0001', 'invalid_transition',
  'dokter approved tidak diputus ulang');

-- update_doctor: nama/SIP memicu pemeriksaan ulang, tarif/bio/durasi tidak
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.update_doctor(pg_temp.id('d1'), '{"fee":125000,"bio":"Bio baru","slot_minutes":30}')$$,
  'klinik mengubah tarif, bio, dan durasi');
select results_eq($$select status, fee, slot_minutes from public.doctors where id = pg_temp.id('d1')$$,
  $$values ('approved'::text, 125000, 30)$$, 'tarif, bio, durasi tidak mengubah status');
select lives_ok($$select public.update_doctor(pg_temp.id('d1'), '{"name":"dr.  Uji Baru"}')$$, 'nama yang sama setelah dirapikan');
select is((select status from public.doctors where id = pg_temp.id('d1')), 'approved', 'nama tidak berubah: status tetap');
select lives_ok($$select public.update_doctor(pg_temp.id('d1'), '{"name":"dr. Uji Baru Sekali"}')$$, 'klinik mengganti nama');
select is((select status from public.doctors where id = pg_temp.id('d1')), 'pending', 'ganti nama: kembali pending');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'admin menyetujui lagi');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.update_doctor(pg_temp.id('d1'), '{"sip":"UJI/SIP/BARU-2"}')$$, 'klinik mengganti SIP');
select is((select status from public.doctors where id = pg_temp.id('d1')), 'pending', 'ganti SIP: kembali pending');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'admin menyetujui SIP baru');

-- set_doctor_active
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$select public.set_doctor_active(pg_temp.id('d1'), false)$$, 'klinik menonaktifkan dokter');
select tests.anon();
select is_empty($$select id from public.doctors where id = pg_temp.id('d1')$$, 'dokter nonaktif tidak tampil');
reset role;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.set_doctor_active(pg_temp.id('d1'), false)$$, 'P0001', 'invalid_transition',
  'menonaktifkan dua kali ditolak');
select lives_ok($$select public.set_doctor_active(pg_temp.id('d1'), true)$$, 'klinik mengaktifkan kembali');
select is((select status from public.doctors where id = pg_temp.id('d1')), 'approved',
  'dokter yang sudah diperiksa kembali approved');

-- Fungsi admin: hanya admin pada sesi kuat --------------------------------------------------------------
select tests.login(tests.uid('admin'), 'aal1', '{password}');
select throws_ok($$select public.add_admin_note('clinic', pg_temp.id('c1'), 'catatan')$$, 'P0001', 'forbidden',
  'admin tanpa authenticator ditolak');
select tests.login(tests.uid('admin'), 'aal2', '{otp,totp}');
select throws_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'P0001', 'forbidden',
  'admin tanpa password ditolak');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.decide_clinic(pg_temp.id('c2'), 'rejected', 'x', null)$$, 'P0001', 'forbidden',
  'klinik tidak bisa decide_clinic');
select throws_ok($$select public.decide_clinic_change(pg_temp.id('chg2'), true, null)$$, 'P0001', 'forbidden',
  'klinik tidak bisa decide_clinic_change');
select throws_ok($$select public.decide_doctor(pg_temp.id('d1'), true, null)$$, 'P0001', 'forbidden',
  'klinik tidak bisa decide_doctor');
select throws_ok($$select public.suspend_clinic(tests.uid('clinic_b'), 'x')$$, 'P0001', 'forbidden',
  'klinik tidak bisa suspend_clinic');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.reactivate_clinic(pg_temp.id('c1'), 'x')$$, 'P0001', 'forbidden',
  'dokter tidak bisa reactivate_clinic');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.add_admin_note('clinic', pg_temp.id('c1'), 'catatan')$$, 'P0001', 'forbidden',
  'user tidak bisa add_admin_note');
select tests.anon();
select throws_ok($$select public.decide_clinic(null, 'approved', null, null)$$, '42501', null,
  'tamu tidak bisa memanggil fungsi admin');
reset role;

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.add_admin_note('clinic', pg_temp.id('c1'), '  ')$$, 'P0001', 'reason_required',
  'catatan kosong ditolak');
select throws_ok($$select public.add_admin_note('rekam_medis', pg_temp.id('c1'), 'x')$$, 'P0001', 'invalid_target',
  'target catatan tak dikenal ditolak');
reset role;
select pg_temp.mark();
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.add_admin_note('clinic', pg_temp.id('c1'), 'Reset authenticator setelah telepon')$$,
  'admin menulis catatan manual');
reset role;
select is(pg_temp.delta(), 1, 'add_admin_note menulis tepat satu log');
select results_eq($$select actor_id, action, reason from public.audit_logs where target_id = pg_temp.id('c1')
  and action = 'admin_note'$$, $$values (tests.uid('admin'), 'admin_note'::text, 'Reset authenticator setelah telepon'::text)$$,
  'log mencatat siapa, apa, dan alasannya');

select * from finish();
rollback;
