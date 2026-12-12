begin;
select plan(67);

-- Kamis 10 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-10 03:00:00+00');

-- Tamu membaca katalog yang disetujui -----------------------------------------------------------------
select tests.anon();
select results_eq(
  $$select name from public.clinics where name like 'Contoh Klinik Uji%' order by name$$,
  $$values ('Contoh Klinik Uji Alfa'::text), ('Contoh Klinik Uji Beta')$$,
  'tamu membaca klinik approved');
select results_eq(
  $$select name from public.doctors where name like '%Uji%' order by name$$,
  $$values ('dr. Uji Andalas'::text), ('dr. Uji Andara'), ('drg. Uji Bestari')$$,
  'tamu membaca dokter approved di klinik approved');
select ok((select count(*) from public.specialties) >= 3, 'tamu membaca spesialisasi');

select throws_ok($$select owner_id from public.clinics$$, '42501', null, 'tamu tidak membaca clinics.owner_id');
select throws_ok($$select user_id from public.doctors$$, '42501', null, 'tamu tidak membaca doctors.user_id');
select throws_ok($$select clinic_id from public.clinic_licenses$$, '42501', null, 'tamu tidak membaca clinic_licenses');
select throws_ok($$select doctor_id from public.doctor_licenses$$, '42501', null, 'tamu tidak membaca doctor_licenses');
select throws_ok($$select id from public.audit_logs$$, '42501', null, 'tamu tidak membaca audit_logs');

-- Status lain dan izin kedaluwarsa disembunyikan ------------------------------------------------------
reset role;
update public.doctors set status = 'pending' where id = 'd0000000-0000-4000-8000-000000000002';
update public.clinics set status = 'submitted' where id = 'c0000000-0000-4000-8000-00000000000b';
select tests.anon();
select results_eq($$select name from public.doctors where name like '%Uji%'$$, $$values ('dr. Uji Andalas'::text)$$,
  'dokter pending dan dokter di klinik submitted tidak terbaca tamu');
select results_eq($$select name from public.clinics where name like 'Contoh Klinik Uji%'$$,
  $$values ('Contoh Klinik Uji Alfa'::text)$$, 'klinik submitted tidak terbaca tamu');

reset role;
update public.clinics set license_expires_on = '2026-12-09' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.anon();
select is_empty($$select name from public.clinics where name like 'Contoh Klinik Uji%'$$,
  'klinik dengan izin kedaluwarsa tidak terbaca tamu');
select is_empty($$select name from public.doctors where name like '%Uji%'$$,
  'dokter di klinik berizin kedaluwarsa tidak terbaca tamu');
reset role;  -- anon tidak punya EXECUTE pada tests.*
select tests.login(tests.uid('patient_a'));
select is_empty($$select name from public.clinics where name like 'Contoh Klinik Uji%'$$,
  'user juga tidak membaca klinik tak bisa dipesan');

reset role;
update public.clinics set license_expires_on = '2026-12-10' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.anon();
select isnt_empty($$select name from public.clinics where name = 'Contoh Klinik Uji Alfa'$$,
  'izin yang berakhir hari ini (WIB) masih berlaku');

reset role;
select ok(private.clinic_bookable('c0000000-0000-4000-8000-00000000000a'), 'clinic_bookable: approved dan izin berlaku');
update public.clinics set license_expires_on = '2099-12-31' where id = 'c0000000-0000-4000-8000-00000000000a';
select ok(not private.clinic_bookable('c0000000-0000-4000-8000-00000000000b'), 'clinic_bookable: submitted tidak bisa dipesan');
update public.clinics set status = 'approved' where id = 'c0000000-0000-4000-8000-00000000000b';
update public.doctors set status = 'approved' where id = 'd0000000-0000-4000-8000-000000000002';
insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
values ('d0000000-0000-4000-8000-000000000003', 7, '09:00', '12:00'),
       ('d0000000-0000-4000-8000-000000000001', 4, '08:00', '12:00');

-- Klinik A vs klinik B --------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select clinic_id from public.clinic_licenses$$,
  $$values ('c0000000-0000-4000-8000-00000000000a'::uuid)$$, 'klinik A hanya membaca izinnya sendiri');
select results_eq($$select doctor_id from public.doctor_licenses order by doctor_id$$,
  $$values ('d0000000-0000-4000-8000-000000000001'::uuid), ('d0000000-0000-4000-8000-000000000002')$$,
  'klinik A hanya membaca SIP dokternya');
select is_empty($$update public.clinics set description = 'diretas' where id = 'c0000000-0000-4000-8000-00000000000b' returning id$$,
  'klinik A tidak bisa mengubah klinik B');
select throws_ok($$update public.doctor_sessions set start_time = '01:00' where doctor_id = 'd0000000-0000-4000-8000-000000000003'$$,
  '42501', null, 'klinik A tidak bisa mengubah jadwal dokter klinik B');
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000003', 1, '08:00', '12:00')$$, '42501', null,
  'klinik A tidak bisa menambah jadwal dokter klinik B');
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000001', 4, '08:00', '12:00')$$, '42501', null,
  'klinik A menulis jadwal hanya lewat save_doctor_sessions, bukan sisip langsung');
reset role;
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000001', 4, '12:00', '08:00')$$, '23514', null,
  'jam selesai harus setelah jam mulai');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select isnt_empty($$update public.clinics set description = 'Buka setiap hari' where id = private.my_clinic() returning id$$,
  'klinik A mengubah deskripsinya');
select lives_ok($$update public.clinics set opening_hours =
  '{"1":[["08:00","12:00"],["13:00","17:00"]],"2":[["08:00","17:00"]],"3":[["08:00","17:00"]],"4":[["08:00","17:00"]],"5":[["08:00","17:00"]],"6":[["08:00","12:00"]]}'
  where id = private.my_clinic()$$, 'klinik A mengubah jam buka (Minggu tutup)');
select throws_ok($$update public.clinics set opening_hours = '{"8":[["08:00","12:00"]]}' where id = private.my_clinic()$$,
  '23514', null, 'jam buka dengan hari tidak sah ditolak');
select throws_ok($$update public.clinics set opening_hours = '{"1":[["8 pagi","12:00"]]}' where id = private.my_clinic()$$,
  '23514', null, 'jam buka dengan format jam tidak sah ditolak');

select throws_ok($$update public.clinics set status = 'approved' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah status');
select throws_ok($$update public.clinics set status_reason = 'x' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah alasan status');
select throws_ok($$update public.clinics set rating_avg = 5, rating_count = 999 where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah rating');
select throws_ok($$update public.clinics set owner_id = auth.uid() where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah pemilik');
select throws_ok($$update public.clinics set license_expires_on = '2100-01-01' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah masa izin');
select throws_ok($$update public.clinics set name = 'Ganti' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah nama langsung');
select throws_ok($$update public.clinics set address = 'Ganti' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah alamat langsung');
select throws_ok($$update public.clinics set district = 'Medan Kota' where id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah kecamatan langsung');
select throws_ok($$update public.doctors set status = 'approved', name = 'x' where clinic_id = private.my_clinic()$$, '42501', null, 'klinik tidak mengubah status atau nama dokter langsung');
select throws_ok($$update public.clinic_licenses set nib = '1234567890123'$$, '42501', null, 'klinik tidak mengubah data izin langsung');
select throws_ok($$insert into public.clinics (owner_id, name, kind, address, district) values (auth.uid(), 'Klinik Liar', 'pratama', 'x', 'Medan Kota')$$,
  '42501', null, 'klinik tidak bisa membuat klinik langsung');

-- Klinik yang belum lolos langkah kedua ditolak database ----------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{otp,totp}');
select is_empty($$select clinic_id from public.clinic_licenses$$, 'klinik tanpa password tidak membaca izinnya');
select is_empty($$update public.clinics set description = 'x' where id = 'c0000000-0000-4000-8000-00000000000a' returning id$$,
  'klinik tanpa password tidak bisa mengubah profil');

-- Klinik yang tidak approved: pemilik masih membaca, tidak menulis ------------------------------------
reset role;
update public.clinics set status = 'suspended', status_reason = 'Uji' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select status, status_reason from public.clinics where id = private.my_clinic()$$,
  $$values ('suspended'::text, 'Uji'::text)$$, 'klinik dibekukan membaca status dan alasannya');
select is_empty($$update public.clinics set description = 'x' where id = private.my_clinic() returning id$$,
  'klinik dibekukan tidak mengubah profil');
reset role;
update public.clinics set status = 'approved', status_reason = null where id = 'c0000000-0000-4000-8000-00000000000a';

-- Dokter dan pasien ----------------------------------------------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select results_eq($$select doctor_id from public.doctor_licenses$$, $$values ('d0000000-0000-4000-8000-000000000001'::uuid)$$,
  'dokter hanya membaca SIP miliknya');
select throws_ok($$update public.doctors set bio = 'x'$$, '42501', null, 'dokter tidak mengubah baris dokter langsung');
select is_empty($$select clinic_id from public.clinic_licenses$$, 'dokter tidak membaca izin klinik');

select tests.login(tests.uid('patient_a'));
select is_empty($$select doctor_id from public.doctor_licenses$$, 'user tidak membaca SIP dokter');
select throws_ok($$insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  values ('d0000000-0000-4000-8000-000000000001', 1, '08:00', '12:00')$$, '42501', null, 'user tidak menambah jadwal');

select tests.anon();
select isnt_empty($$select id from public.doctor_sessions where doctor_id = 'd0000000-0000-4000-8000-000000000001'$$,
  'tamu membaca jadwal dokter approved');

-- Direktori OSM ---------------------------------------------------------------------------------------
reset role;
insert into public.directory_clinics (osm_id, name, lat, lng, district, claimed_by) values
  (900000001, 'Contoh Direktori Uji Bebas', 3.59, 98.67, 'Medan Kota', null),
  (900000002, 'Contoh Direktori Uji Diklaim', 3.58, 98.66, 'Medan Area', 'c0000000-0000-4000-8000-00000000000a');
select tests.anon();
select results_eq($$select name from public.directory_clinics where name like 'Contoh Direktori Uji%'$$,
  $$values ('Contoh Direktori Uji Bebas'::text)$$, 'tamu membaca entri direktori yang belum diklaim');

-- Kecamatan dibatasi 21 kecamatan Medan --------------------------------------------------------------
reset role;
select throws_ok($$update public.clinics set district = 'Binjai Kota' where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  '23514', null, 'kecamatan di luar Kota Medan ditolak');

-- search_clinics --------------------------------------------------------------------------------------
select tests.anon();
select results_eq($$select name from public.search_clinics('klinik uji alfa', null, null, false, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Alfa'::text)$$, 'cari lewat nama klinik');
select results_eq($$select name from public.search_clinics('Uji Bestari', null, null, false, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Beta'::text)$$, 'cari lewat nama dokter');
select ok('Contoh Klinik Uji Beta' in (select name from public.search_clinics('gigi', null, null, false, 'name', 50, 0)),
  'cari lewat nama spesialis');
select results_eq($$select name from public.search_clinics('Uji', null, (select id from public.specialties where name = 'Gigi'), false, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Beta'::text)$$, 'filter spesialis');
select results_eq($$select name from public.search_clinics('Uji', 'Medan Baru', null, false, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Alfa'::text)$$, 'filter kecamatan');
select results_eq($$select name from public.search_clinics('Uji', null, null, true, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Alfa'::text)$$, 'buka hari ini (Kamis WIB): hanya Alfa');

reset role;
select tests.set_clock('2026-12-13 16:00:00+00');  -- Minggu 23.00 WIB
select tests.anon();
select results_eq($$select name from public.search_clinics('Uji', null, null, true, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Beta'::text)$$, 'Minggu malam WIB: Beta buka, Alfa tutup');
reset role;
select tests.set_clock('2026-12-13 17:30:00+00');  -- Senin 00.30 WIB, masih Minggu di UTC
select tests.anon();
select results_eq($$select name from public.search_clinics('Uji', null, null, true, 'name', 20, 0)$$,
  $$values ('Contoh Klinik Uji Alfa'::text)$$, 'hari dihitung dalam WIB, bukan UTC');

reset role;
update public.clinics set rating_avg = 4.8, rating_count = 10 where id = 'c0000000-0000-4000-8000-00000000000b';
update public.clinics set status = 'needs_revision' where name = 'Contoh Klinik Uji Alfa';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select name from public.search_clinics('Uji Alfa', null, null, false, 'name', 20, 0)$$,
  'pencarian tidak memuat klinik yang belum approved, walau pencarinya pemilik klinik');
reset role;
update public.clinics set status = 'approved' where name = 'Contoh Klinik Uji Alfa';
select tests.anon();
select results_eq($$select name from public.search_clinics('Contoh Klinik Uji', null, null, false, 'rating', 20, 0)$$,
  $$values ('Contoh Klinik Uji Beta'::text), ('Contoh Klinik Uji Alfa')$$, 'urut rating');
select results_eq($$select name from public.search_clinics('Contoh Klinik Uji', null, null, false, 'name', 1, 1)$$,
  $$values ('Contoh Klinik Uji Beta'::text)$$, 'limit dan offset');
select results_eq($$select name from public.search_clinics('Uji_Alfa', null, null, false, 'name', 20, 0)$$,
  $$select name from public.clinics where false$$, 'karakter wildcard di kata kunci diperlakukan harfiah');

-- Tes umum --------------------------------------------------------------------------------------------
reset role;
select is_empty(
  $$select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind in ('r', 'p') and not c.relrowsecurity$$,
  'setiap tabel public punya RLS aktif');
select is_empty(
  $$select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and p.prosecdef
      and not coalesce('search_path=""' = any(p.proconfig), false)$$,
  'setiap fungsi security definer memakai search_path kosong');
select is_empty(
  $$select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname in ('public', 'private') and p.prosecdef
      and (p.proacl is null or exists (select 1 from aclexplode(p.proacl) a
                                       where a.grantee = 0 and a.privilege_type = 'EXECUTE'))$$,
  'tidak ada fungsi security definer yang bisa dijalankan PUBLIC');
-- Daftar putih eksplisit: (tanda tangan lengkap, peran). Dicocokkan per tanda tangan, bukan per nama, jadi
-- fungsi kembaran dengan argumen lain tetap tertangkap. Fungsi definer lain di public tidak boleh terbuka.
select is_empty(
  $$select p.oid::regprocedure::text || ' -> ' || r.rolname
    from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    cross join (values ('anon'), ('authenticated')) as r (rolname)
    where n.nspname = 'public' and p.prosecdef
      and has_function_privilege(r.rolname, p.oid, 'EXECUTE')
      and (p.oid, r.rolname::text) not in (
        select w.sig::regprocedure::oid, w.rolname
        from (values
          ('public.complete_profile(text,text,boolean)', 'authenticated'),
          ('public.start_clinic(uuid)', 'authenticated'),
          ('public.save_clinic_draft(jsonb)', 'authenticated'),
          ('public.submit_clinic()', 'authenticated'),
          ('public.request_clinic_change(jsonb)', 'authenticated'),
          ('public.add_doctor(jsonb)', 'authenticated'),
          ('public.update_doctor(uuid,jsonb)', 'authenticated'),
          ('public.set_doctor_active(uuid,boolean)', 'authenticated'),
          ('public.create_doctor_invite(uuid)', 'authenticated'),
          ('public.accept_doctor_invite(text)', 'authenticated'),
          ('public.decide_clinic(uuid,text,text,jsonb)', 'authenticated'),
          ('public.decide_clinic_change(uuid,boolean,text)', 'authenticated'),
          ('public.decide_doctor(uuid,boolean,text)', 'authenticated'),
          ('public.suspend_clinic(uuid,text)', 'authenticated'),
          ('public.reactivate_clinic(uuid,text)', 'authenticated'),
          ('public.add_admin_note(text,uuid,text)', 'authenticated'),
          -- Booking dan antrean (Task 8). Tamu hanya boleh available_slots.
          ('public.available_slots(uuid,date)', 'anon'),
          ('public.available_slots(uuid,date)', 'authenticated'),
          ('public.save_doctor_sessions(uuid,jsonb)', 'authenticated'),
          ('public.book(uuid,timestamptz,text)', 'authenticated'),
          ('public.cancel_my_appointment(uuid)', 'authenticated'),
          ('public.reschedule(uuid,timestamptz)', 'authenticated'),
          ('public.create_patient_code()', 'authenticated'),
          ('public.check_in(text)', 'authenticated'),
          ('public.add_walk_in(uuid,text,text,text)', 'authenticated'),
          ('public.clinic_cancel(uuid,text)', 'authenticated'),
          ('public.mark_no_show(uuid)', 'authenticated'),
          ('public.time_off_conflicts(uuid,date,date)', 'authenticated'),
          ('public.add_time_off(uuid,date,date,text,boolean)', 'authenticated'),
          ('public.call_next()', 'authenticated'),
          ('public.skip_patient(uuid)', 'authenticated'),
          -- Rekam medis dan tagihan (Task 9). Tamu tidak boleh apa pun.
          ('public.submit_record(uuid,jsonb)', 'authenticated'),
          ('public.add_addendum(uuid,text)', 'authenticated'),
          ('public.create_invoice(uuid,jsonb)', 'authenticated'),
          ('public.pay_invoice(uuid,text)', 'authenticated'),
          ('public.void_invoice(uuid,text)', 'authenticated'),
          -- Ulasan dan laporan (Task 13). Tamu tidak boleh apa pun.
          ('public.add_review(uuid,int,text)', 'authenticated'),
          ('public.my_reviews()', 'authenticated'),
          ('public.reply_review(uuid,text)', 'authenticated'),
          ('public.hide_review(uuid,text)', 'authenticated'),
          ('public.report(uuid,uuid,text)', 'authenticated'),
          ('public.resolve_report(uuid,text,text)', 'authenticated'),
          -- Laporan klinik (Task 14). Tamu tidak boleh apa pun.
          ('public.clinic_report(date,date)', 'authenticated'),
          -- Hapus akun dan direktori (Task 15). Tamu tidak boleh apa pun.
          ('public.delete_my_account()', 'authenticated'),
          ('public.hide_directory_clinic(uuid,text)', 'authenticated')
        ) as w (sig, rolname))$$,
  'fungsi security definer di public hanya terbuka untuk anon/authenticated sesuai daftar putih');
select is_empty(
  $$select c.relname::text from pg_class c join pg_namespace n on n.oid = c.relnamespace
    where n.nspname = 'public' and c.relkind = 'v'
      and not coalesce(c.reloptions @> array['security_invoker=true'], false)$$,
  'setiap view public memakai security_invoker');

select * from finish();
rollback;
