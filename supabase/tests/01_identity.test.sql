begin;
select plan(45);

-- Pendaftaran: peran selalu 'user', metadata diabaikan ---------------------------------------------
insert into auth.users (id, instance_id, aud, role, email, raw_user_meta_data, raw_app_meta_data, created_at, updated_at)
values ('b0000000-0000-4000-8000-000000000001', '00000000-0000-0000-0000-000000000000', 'authenticated',
        'authenticated', 'baru@uji.klinikku.invalid', '{"role":"admin","full_name":"Penyusup"}',
        '{"provider":"email","role":"admin"}', now(), now());

select is((select role from public.profiles where id = 'b0000000-0000-4000-8000-000000000001'),
  'user', 'akun baru selalu user walau metadata pendaftaran meminta admin');
select is((select full_name from public.profiles where id = 'b0000000-0000-4000-8000-000000000001'),
  null, 'metadata pendaftaran tidak disalin ke profil');

-- Peran tidak bisa diubah lewat API -------------------------------------------------------------------
select tests.login('b0000000-0000-4000-8000-000000000001');
select throws_ok($$update public.profiles set role = 'admin' where id = auth.uid()$$, '42501', null,
  'user tidak bisa mengubah perannya');
select throws_ok($$insert into public.profiles (id, role) values (gen_random_uuid(), 'admin')$$, '42501', null,
  'user tidak bisa membuat profil sendiri');
select throws_ok($$delete from public.profiles where id = auth.uid()$$, '42501', null,
  'user tidak bisa menghapus profil lewat API');

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$update public.profiles set role = 'admin' where id = auth.uid()$$, '42501', null,
  'klinik tidak bisa menaikkan perannya');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$update public.profiles set role = 'clinic' where id = tests.uid('patient_b')$$, '42501', null,
  'admin pun tidak mengubah peran lewat API');

select tests.anon();
select throws_ok($$update public.profiles set role = 'admin'$$, '42501', null, 'tamu tidak bisa mengubah peran');

-- complete_profile ------------------------------------------------------------------------------------
reset role;  -- anon tidak punya EXECUTE pada tests.*
select tests.login('b0000000-0000-4000-8000-000000000001');
select throws_ok($$select public.complete_profile('Budi Uji', '081234567890', false)$$, 'P0001', 'consent_required',
  'tanpa persetujuan gagal consent_required');
select throws_ok($$select public.complete_profile('Budi Uji', '081234567890', null)$$, 'P0001', 'consent_required',
  'persetujuan kosong gagal consent_required');
select throws_ok($$select public.complete_profile('  ', '081234567890', true)$$, 'P0001', 'invalid_name',
  'nama kosong ditolak');
select throws_ok($$select public.complete_profile('Budi Uji', '12ab', true)$$, 'P0001', 'invalid_phone',
  'nomor HP tidak sah ditolak');
select lives_ok($$select public.complete_profile(' Budi Uji ', '0812-3456-7890', true)$$, 'profil dilengkapi');

reset role;
select results_eq(
  $$select full_name, phone, role, consent_at is not null from public.profiles
    where id = 'b0000000-0000-4000-8000-000000000001'$$,
  $$values ('Budi Uji'::text, '081234567890'::text, 'user'::text, true)$$,
  'nama dan HP tersimpan rapi, peran tetap user, waktu persetujuan dicatat');

select tests.anon();
select throws_ok($$select public.complete_profile('Tamu', '081234567890', true)$$, '42501', null,
  'tamu tidak bisa memanggil complete_profile');

-- Membaca profil --------------------------------------------------------------------------------------
reset role;
select tests.login(tests.uid('patient_a'));
select results_eq($$select id from public.profiles$$, $$values (tests.uid('patient_a'))$$,
  'user hanya membaca profilnya sendiri');

select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select is((select role from public.profiles where id = auth.uid()), 'clinic',
  'akun klinik membaca profil sendiri pada aal1');

select tests.login(tests.uid('admin'), 'aal1', '{password}');
select is((select count(*)::int from public.profiles), 1, 'admin pada aal1 hanya membaca profilnya');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.profiles where id in (select tests.uid(n) from unnest(array[
    'patient_a','patient_b','clinic_a','clinic_b','doctor_a','doctor_a2','doctor_b','admin']) n)),
  6, 'admin kuat membaca tepat 6 profil mitra dari 8 akun tetap');
select is_empty($$select id from public.profiles where id in (tests.uid('patient_a'), tests.uid('patient_b'))$$,
  'admin kuat tidak membaca profil pasien (nama/telepon)');
select results_eq($$select id from public.profiles where id in (tests.uid('clinic_a'), tests.uid('doctor_a')) order by id$$,
  $$values (tests.uid('clinic_a')), (tests.uid('doctor_a'))$$, 'admin kuat membaca profil klinik dan dokter');

select tests.anon();
select throws_ok($$select id from public.profiles$$, '42501', null, 'tamu tidak membaca profiles');

-- my_role / my_clinic / my_doctor ---------------------------------------------------------------------
reset role;
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select is(private.my_role(), null, 'klinik aal1: my_role null');
select tests.login(tests.uid('clinic_a'), 'aal2', '{otp,totp}');
select is(private.my_role(), null, 'klinik aal2 lewat kode email + authenticator: my_role null');
select is(private.my_clinic(), null, 'klinik tanpa password: my_clinic null');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is(private.my_role(), 'clinic', 'klinik aal2 dengan password + authenticator: clinic');
select is(private.my_clinic(), 'c0000000-0000-4000-8000-00000000000a'::uuid, 'my_clinic klinik A');
select is(private.my_active_clinic(), 'c0000000-0000-4000-8000-00000000000a'::uuid, 'my_active_clinic klinik A');

select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is(private.my_doctor(), 'd0000000-0000-4000-8000-000000000001'::uuid, 'my_doctor dokter A');
select is(private.my_clinic(), null, 'dokter bukan pemilik klinik');

select tests.login(tests.uid('patient_a'), 'aal2', '{otp,totp}');
select is(private.my_role(), 'user', 'user aal2 tetap user');
select is(private.my_clinic(), null, 'user aal2 tanpa klinik bukan galat');

select tests.anon();
select is(private.my_role(), null, 'tamu: my_role null');

-- Waktu WIB --------------------------------------------------------------------------------------------
reset role;
select tests.login(tests.uid('patient_a'));
select tests.set_clock('2026-12-10 17:30:00+00');
select is(private.today(), '2026-12-11'::date, 'today memakai tanggal WIB (UTC+7)');
select is(current_user::text, 'authenticated', 'set_clock memulihkan peran aktif');
select tests.anon();
select throws_ok($$select tests.uid('admin')$$, '42501', null, 'anon tidak bisa menjalankan pembantu tes');

-- audit_logs -------------------------------------------------------------------------------------------
reset role;
select private.log('uji', 'clinic', 'c0000000-0000-4000-8000-00000000000a', 'catatan uji');

select tests.login(tests.uid('patient_a'));
select is_empty($$select id from public.audit_logs$$, 'user tidak membaca audit_logs');
select throws_ok($$select private.log('palsu', 'clinic', null, null)$$, '42501', null,
  'user tidak bisa memanggil private.log');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.audit_logs$$, 'klinik tidak membaca audit_logs');
select tests.login(tests.uid('admin'), 'aal1', '{password}');
select is_empty($$select id from public.audit_logs$$, 'admin aal1 tidak membaca audit_logs');

select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select ok(exists(select 1 from public.audit_logs where action = 'uji' and actor_id is null),
  'admin kuat membaca audit_logs');
select throws_ok($$update public.audit_logs set reason = 'ubah'$$, '42501', null, 'admin tidak bisa mengubah log');
select throws_ok($$delete from public.audit_logs$$, '42501', null, 'admin tidak bisa menghapus log');
select throws_ok($$insert into public.audit_logs (action, target) values ('palsu', 'x')$$, '42501', null,
  'admin tidak bisa menulis log langsung');

reset role;
select throws_ok($$update public.audit_logs set reason = 'ubah'$$, 'P0001', 'forbidden',
  'log tidak bisa diubah, bahkan oleh pemilik tabel');

select * from finish();
rollback;
