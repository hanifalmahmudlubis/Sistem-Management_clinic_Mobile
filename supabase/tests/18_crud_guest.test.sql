-- Tamu (anon) dan inventaris hak tulis seluruh peran API. Daftar di sini sengaja lengkap: hak baru pada tabel,
-- kolom, atau fungsi membuat tes gagal sampai daftar (dan docs/TEST_MATRIX.md) diperbarui secara sadar.
begin;
select plan(17);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

create temp view grants as
  select r.rolname, c.relname::text as tbl, p.priv
  from pg_class c join pg_namespace n on n.oid = c.relnamespace
  cross join (values ('anon'), ('authenticated')) r (rolname)
  cross join (values ('SELECT'), ('INSERT'), ('UPDATE'), ('DELETE'), ('TRUNCATE')) p (priv)
  where n.nspname = 'public' and c.relkind in ('r', 'p', 'v')
    and case when p.priv in ('DELETE', 'TRUNCATE') then has_table_privilege(r.rolname, c.oid, p.priv)
             else has_any_column_privilege(r.rolname, c.oid, p.priv) end;

select is_empty($$select tbl, priv from grants where rolname = 'anon' and priv <> 'SELECT'$$,
  'tamu tidak punya hak tulis pada tabel public mana pun');
select set_eq($$select tbl from grants where rolname = 'anon' and priv = 'SELECT'$$,
  $$values ('clinics'), ('directory_clinics'), ('doctor_sessions'), ('doctors'), ('reviews'), ('specialties')$$,
  'tamu hanya bisa membaca katalog, jadwal, direktori, dan ulasan');
select set_eq($$select tbl || ':' || priv from grants where rolname = 'authenticated' and priv <> 'SELECT'$$,
  $$values ('appointment_notes:UPDATE'), ('clinics:UPDATE'), ('favorites:INSERT'), ('favorites:DELETE'),
    ('health_profiles:INSERT'), ('health_profiles:UPDATE'), ('notifications:UPDATE'), ('services:INSERT'),
    ('services:UPDATE')$$,
  'hak tulis langsung akun masuk tepat seperti daftar');
select set_eq(
  $$select c.relname || '.' || a.attname || ':' || p.priv
    from pg_class c join pg_namespace n on n.oid = c.relnamespace
    join pg_attribute a on a.attrelid = c.oid and a.attnum > 0 and not a.attisdropped
    cross join (values ('INSERT'), ('UPDATE')) p (priv)
    where n.nspname = 'public' and c.relkind in ('r', 'p')
      and has_column_privilege('authenticated', c.oid, a.attnum, p.priv)$$,
  $$values ('appointment_notes.complaint:UPDATE'), ('clinics.description:UPDATE'), ('clinics.opening_hours:UPDATE'),
    ('favorites.user_id:INSERT'), ('favorites.clinic_id:INSERT'),
    ('health_profiles.user_id:INSERT'), ('health_profiles.birth_date:INSERT'), ('health_profiles.gender:INSERT'),
    ('health_profiles.allergies:INSERT'), ('health_profiles.birth_date:UPDATE'), ('health_profiles.gender:UPDATE'),
    ('health_profiles.allergies:UPDATE'), ('notifications.read_at:UPDATE'),
    ('services.clinic_id:INSERT'), ('services.name:INSERT'), ('services.price:INSERT'), ('services.active:INSERT'),
    ('services.name:UPDATE'), ('services.price:UPDATE'), ('services.active:UPDATE')$$,
  'kolom yang bisa ditulis akun masuk tepat seperti daftar');
select set_eq(
  $$select p.proname::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and has_function_privilege('anon', p.oid, 'EXECUTE')$$,
  $$values ('available_slots'), ('search_clinics')$$,
  'tamu hanya bisa memanggil pencarian dan slot kosong');

-- Perilaku nyata sebagai tamu --------------------------------------------------------------------------------
select tests.anon();
select isnt_empty($$select id from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$, 'tamu R klinik approved');
select isnt_empty($$select id from public.doctors where id = 'd0000000-0000-4000-8000-000000000001'$$, 'tamu R dokter approved');
select isnt_empty($$select id from public.specialties$$, 'tamu R spesialisasi');
select isnt_empty($$select id from public.directory_clinics$$, 'tamu R direktori');
select throws_ok($$update public.clinics set description = 'x'$$, '42501', null, 'tamu U klinik ditolak');
select throws_ok($$delete from public.doctor_sessions$$, '42501', null, 'tamu D jadwal ditolak');
select throws_ok($$insert into public.health_profiles (user_id) values (gen_random_uuid())$$, '42501', null,
  'tamu C profil kesehatan ditolak');
select throws_ok($$delete from public.reviews$$, '42501', null, 'tamu D ulasan ditolak');
select throws_ok($$select id from public.services$$, '42501', null, 'tamu R daftar tarif ditolak');
select throws_ok($$select public.create_patient_code()$$, '42501', null, 'tamu tidak membuat kode pasien');
select throws_ok($$select public.start_clinic(null)$$, '42501', null, 'tamu tidak mendaftarkan klinik');
select throws_ok($$select public.check_in('ABCDEF')$$, '42501', null, 'tamu tidak check-in');
reset role;

select * from finish();
rollback;
