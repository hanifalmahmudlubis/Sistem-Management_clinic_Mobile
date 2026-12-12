-- Daftar tarif dan tagihan (spec §9): catatan pembayaran di klinik, total dihitung database, lunas tidak bisa diubah.
begin;
select plan(89);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.v(p_k text) returns text language sql stable as $$ select v from vals where k = p_k $$;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;
create function pg_temp.items() returns jsonb language sql immutable as $$
  select '[{"name":"Konsultasi dokter","price":150000,"qty":1,"total":1},{"name":" Obat batuk ","price":20000,"qty":2}]'::jsonb
$$;
grant execute on function pg_temp.v(text), pg_temp.id(text), pg_temp.items() to anon, authenticated;

-- e1..e7: janji klinik A (e5 klinik B) dengan berbagai status; e6 kunjungan langsung tanpa akun.
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, completed_at)
values
  ('eb000000-0000-4000-8000-0000000000e1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', false,
   'completed', '2026-12-11 01:20+00'),
  ('eb000000-0000-4000-8000-0000000000e2', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_b'), 'Uji patient_b', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', false,
   'completed', '2026-12-11 01:20+00'),
  ('eb000000-0000-4000-8000-0000000000e3', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-12 02:00+00', '2026-12-12 02:15+00', false,
   'confirmed', null),
  ('eb000000-0000-4000-8000-0000000000e4', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 02:30+00', '2026-12-11 02:45+00', false,
   'cancelled', null),
  ('eb000000-0000-4000-8000-0000000000e5', 'c0000000-0000-4000-8000-00000000000b', 'd0000000-0000-4000-8000-000000000003',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:30+00', false,
   'completed', '2026-12-11 01:40+00'),
  ('eb000000-0000-4000-8000-0000000000e6', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   null, 'Uji Tanpa Akun', '081200000077', '2026-12-11 02:00+00', '2026-12-11 02:15+00', true,
   'completed', '2026-12-11 02:20+00'),
  ('eb000000-0000-4000-8000-0000000000e7', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 02:30+00', '2026-12-11 02:45+00', false,
   'completed', '2026-12-11 02:50+00');
-- Rekam medis pada e1, untuk memastikan tagihan tidak membuka jalan ke diagnosis.
insert into public.medical_records (appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name, assessment)
values ('eb000000-0000-4000-8000-0000000000e1', tests.uid('doctor_a'), tests.uid('patient_a'), 'Uji patient_a',
  'dr. Uji Andalas', 'Contoh Klinik Uji Alfa', 'Diagnosis rahasia');

-- Struktur --------------------------------------------------------------------------------------------
select is_empty(
  $$select t || ':' || r || ':' || p from unnest(array['public.invoices', 'public.invoice_items', 'public.invoice_counters']) t
    cross join unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) p
    where has_table_privilege(r, t, p)$$,
  'tagihan, rinciannya, dan penghitung nomor tidak bisa ditulis langsung lewat API');
select ok(not has_table_privilege('authenticated', 'public.invoice_counters', 'SELECT'),
  'penghitung nomor tagihan tidak terbaca lewat API');
select is_empty(
  $$select table_name || '.' || column_name from information_schema.columns
    where table_schema = 'public' and table_name in ('invoices', 'invoice_items')
      and column_name in ('subjective', 'objective', 'assessment', 'plan', 'prescriptions', 'patient_note',
                          'diagnosis', 'record_id')$$,
  'tagihan dan rinciannya tidak punya kolom diagnosis atau resep');

-- Daftar tarif ---------------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$with s as (insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Konsultasi umum', 50000) returning id)
  insert into vals select 'svc', id::text from s$$,
  'klinik approved menambah layanan');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Tarif minus', -1)$$, '23514', null, 'tarif negatif ditolak');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000b', 'Layanan titipan', 1000)$$, '42501', null,
  'klinik tidak bisa menambah layanan klinik lain');
select lives_ok($$update public.services set price = 60000, active = false where id = pg_temp.id('svc')$$,
  'klinik mengubah tarif dan menonaktifkan layanannya');
select results_eq($$select price, active from public.services where id = pg_temp.id('svc')$$,
  $$values (60000, false)$$, 'perubahan tarif tersimpan');
select throws_ok($$delete from public.services where id = pg_temp.id('svc')$$, '42501', null,
  'layanan tidak dihapus (cukup dinonaktifkan)');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Tanpa authenticator', 1000)$$, '42501', null,
  'klinik tanpa authenticator tidak bisa menambah layanan');
select tests.login(tests.uid('patient_a'));
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Pasien', 1000)$$, '42501', null, 'pasien tidak bisa menambah layanan');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select is_empty($$select id from public.services where clinic_id = 'c0000000-0000-4000-8000-00000000000a'$$,
  'klinik lain tidak membaca daftar tarif klinik A');
update public.services set price = 1 where id = pg_temp.id('svc');
reset role;
select is((select price from public.services where id = pg_temp.id('svc')), 60000,
  'klinik lain tidak bisa mengubah tarif klinik A');
insert into public.services (clinic_id, name, price)
select 'c0000000-0000-4000-8000-00000000000a', 'Layanan uji ' || n, 1000 from generate_series(1, 199) n;
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$insert into public.services (clinic_id, name, price)
  values ('c0000000-0000-4000-8000-00000000000a', 'Layanan ke-201', 1000)$$, 'P0001', 'service_limit',
  'maksimal 200 layanan per klinik');
reset role;

-- create_invoice: siapa ------------------------------------------------------------------------------
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e1', pg_temp.items())$$,
  'P0001', 'forbidden', 'dokter tidak bisa membuat tagihan');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e1', pg_temp.items())$$,
  'P0001', 'forbidden', 'pasien tidak bisa membuat tagihan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e1', pg_temp.items())$$,
  'P0001', 'forbidden', 'admin tidak bisa membuat tagihan');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e1', pg_temp.items())$$,
  'P0001', 'forbidden', 'klinik tanpa authenticator tidak bisa membuat tagihan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e5', pg_temp.items())$$,
  'P0001', 'not_found', 'klinik tidak bisa menagih janji klinik lain');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e3', pg_temp.items())$$,
  'P0001', 'invalid_transition', 'janji yang belum datang tidak bisa ditagih');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e4', pg_temp.items())$$,
  'P0001', 'invalid_transition', 'janji batal tidak bisa ditagih');

-- create_invoice: rincian ----------------------------------------------------------------------------
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Diskon","price":-5000,"qty":1}]')$$, 'P0001', 'invalid_items', 'harga negatif ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000,"qty":0}]')$$, 'P0001', 'invalid_items', 'jumlah 0 ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000,"qty":-2}]')$$, 'P0001', 'invalid_items', 'jumlah negatif ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000,"qty":1.5}]')$$, 'P0001', 'invalid_items', 'jumlah pecahan ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000.5,"qty":1}]')$$, 'P0001', 'invalid_items', 'harga pecahan ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":"5000","qty":1}]')$$, 'P0001', 'invalid_items', 'harga berupa teks ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":99999999999999999999,"qty":1}]')$$, 'P0001', 'invalid_items',
  'harga sangat besar ditolak tanpa luapan bilangan');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000,"qty":1000000}]')$$, 'P0001', 'invalid_items', 'jumlah sangat besar ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"   ","price":5000,"qty":1}]')$$, 'P0001', 'invalid_items', 'nama rincian kosong ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Obat","price":5000,"qty":1,"diagnosis":"Flu"}]')$$, 'P0001', 'invalid_items',
  'kunci rincian di luar daftar ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7', '[]')$$,
  'P0001', 'invalid_items', 'tagihan tanpa rincian ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7', '{"total":0}')$$,
  'P0001', 'invalid_items', 'rincian bukan daftar ditolak');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  (select jsonb_agg(jsonb_build_object('name', 'Item ' || n, 'price', 1000, 'qty', 1)) from generate_series(1, 31) n))$$,
  'P0001', 'invalid_items', 'lebih dari 30 rincian ditolak');

-- create_invoice: hasil ------------------------------------------------------------------------------
select lives_ok($$insert into vals select 'inv1', public.create_invoice('eb000000-0000-4000-8000-0000000000e1',
  pg_temp.items())::text$$, 'klinik membuat tagihan janji selesai');
select results_eq(
  $$select number, status, total, method, paid_at, patient_id, patient_name, clinic_id, appointment_id
    from public.invoices where id = pg_temp.id('inv1')$$,
  $$values ('INV-20261211-001'::text, 'unpaid'::text, 190000::bigint, null::text, null::timestamptz,
            tests.uid('patient_a'), 'Uji patient_a'::text, 'c0000000-0000-4000-8000-00000000000a'::uuid,
            'eb000000-0000-4000-8000-0000000000e1'::uuid)$$,
  'total dihitung server (150000 + 2 x 20000) walau klien mengirim total; nomor pertama hari ini');
select results_eq($$select name, price, qty from public.invoice_items where invoice_id = pg_temp.id('inv1') order by price desc$$,
  $$values ('Konsultasi dokter'::text, 150000, 1), ('Obat batuk', 20000, 2)$$, 'rincian tersimpan dan dirapikan');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e1', pg_temp.items())$$,
  'P0001', 'invoice_exists', 'satu janji hanya satu tagihan aktif');
select lives_ok($$insert into vals select 'inv2', public.create_invoice('eb000000-0000-4000-8000-0000000000e2',
  '[{"name":"Konsultasi","price":0,"qty":1}]')::text$$, 'tagihan bernilai 0 diterima');
select lives_ok($$insert into vals select 'inv6', public.create_invoice('eb000000-0000-4000-8000-0000000000e6',
  '[{"name":"Konsultasi","price":100000,"qty":1}]')::text$$, 'kunjungan tanpa akun bisa ditagih');
select results_eq($$select number, patient_id, total from public.invoices
  where id in (pg_temp.id('inv2'), pg_temp.id('inv6')) order by number$$,
  $$values ('INV-20261211-002'::text, tests.uid('patient_b'), 0::bigint), ('INV-20261211-003', null, 100000)$$,
  'nomor berurutan per klinik per hari');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'inv5', public.create_invoice('eb000000-0000-4000-8000-0000000000e5',
  '[{"name":"Tambal gigi","price":250000,"qty":1}]')::text$$, 'klinik B membuat tagihan');
reset role;
select is((select number from public.invoices where id = pg_temp.id('inv5')), 'INV-20261211-001',
  'nomor tagihan dihitung terpisah per klinik');

-- pay_invoice ----------------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv1'), 'bitcoin')$$, 'P0001', 'invalid_method',
  'metode di luar tunai/transfer/qris/debit ditolak');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv1'), null)$$, 'P0001', 'invalid_method', 'metode kosong ditolak');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv5'), 'cash')$$, 'P0001', 'not_found',
  'klinik tidak bisa melunasi tagihan klinik lain');
select lives_ok($$select public.pay_invoice(pg_temp.id('inv1'), 'qris')$$, 'klinik mencatat pelunasan');
select results_eq($$select status, method, paid_at from public.invoices where id = pg_temp.id('inv1')$$,
  $$values ('paid'::text, 'qris'::text, '2026-12-11 03:00:00+00'::timestamptz)$$, 'lunas dengan metode dan jam server');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv1'), 'cash')$$, 'P0001', 'invalid_transition',
  'tagihan lunas tidak bisa dilunasi lagi');
select throws_ok($$update public.invoices set total = 1 where id = pg_temp.id('inv1')$$, '42501', null,
  'klinik tidak bisa mengubah tagihan langsung');
select throws_ok($$insert into public.invoice_items (invoice_id, name, price, qty) values (pg_temp.id('inv1'), 'x', 1, 1)$$,
  '42501', null, 'klinik tidak bisa menambah rincian langsung');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv2'), 'cash')$$, 'P0001', 'forbidden',
  'dokter tidak bisa mencatat pelunasan');
reset role;
select throws_ok($$update public.invoices set total = 1 where id = pg_temp.id('inv1')$$, 'P0001', 'forbidden',
  'tagihan lunas tidak bisa diubah, bahkan oleh pemilik database');
select throws_ok($$update public.invoices set status = 'unpaid', method = null, paid_at = null where id = pg_temp.id('inv1')$$,
  'P0001', 'forbidden', 'tagihan lunas tidak bisa dikembalikan menjadi belum lunas');
select throws_ok($$update public.invoice_items set price = 0 where invoice_id = pg_temp.id('inv1')$$, 'P0001', 'forbidden',
  'rincian tagihan tidak bisa diubah');
select throws_ok($$insert into public.invoices (clinic_id, appointment_id, patient_name, number, total)
  values ('c0000000-0000-4000-8000-00000000000a', 'eb000000-0000-4000-8000-0000000000e7', 'x', 'INV-20261211-001', 0)$$,
  '23505', null, 'nomor tagihan unik per klinik (batasan database)');

-- void_invoice ---------------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select public.void_invoice(pg_temp.id('inv1'), null)$$, 'P0001', 'reason_required', 'batal tanpa alasan ditolak');
select throws_ok($$select public.void_invoice(pg_temp.id('inv1'), '  abcd  ')$$, 'P0001', 'reason_too_short',
  'alasan kurang dari 5 karakter ditolak');
select throws_ok($$select public.void_invoice(pg_temp.id('inv1'), repeat('a', 301))$$, 'P0001', 'invalid_payload',
  'alasan lebih dari 300 karakter ditolak');
select throws_ok($$select public.void_invoice(pg_temp.id('inv5'), 'Salah catat')$$, 'P0001', 'not_found',
  'klinik tidak bisa membatalkan tagihan klinik lain');
select lives_ok($$select public.void_invoice(pg_temp.id('inv1'), 'Salah catat tarif')$$, 'tagihan lunas dibatalkan dengan alasan');
select results_eq($$select status, void_reason, method, total from public.invoices where id = pg_temp.id('inv1')$$,
  $$values ('void'::text, 'Salah catat tarif'::text, 'qris'::text, 190000::bigint)$$,
  'batal menyimpan alasan; metode dan total tetap');
select throws_ok($$select public.void_invoice(pg_temp.id('inv1'), 'Batal lagi')$$, 'P0001', 'invalid_transition',
  'tagihan batal tidak bisa dibatalkan lagi');
select throws_ok($$select public.pay_invoice(pg_temp.id('inv1'), 'cash')$$, 'P0001', 'invalid_transition',
  'tagihan batal tidak bisa dilunasi');
select lives_ok($$select public.void_invoice(pg_temp.id('inv2'), 'Pasien tidak jadi')$$, 'tagihan belum lunas bisa dibatalkan');
select lives_ok($$insert into vals select 'inv1b', public.create_invoice('eb000000-0000-4000-8000-0000000000e1',
  '[{"name":"Konsultasi dokter","price":150000,"qty":1}]')::text$$, 'setelah batal, janji bisa ditagih ulang');
reset role;
select is((select number from public.invoices where id = pg_temp.id('inv1b')), 'INV-20261211-004',
  'tagihan ulang mendapat nomor baru');
select throws_ok($$update public.invoices set void_reason = 'Ubah alasan' where id = pg_temp.id('inv1')$$, 'P0001', 'forbidden',
  'tagihan batal tidak bisa diubah');
select results_eq($$select actor_id, action from public.audit_logs where target = 'invoice' and target_id = pg_temp.id('inv1')$$,
  $$values (tests.uid('clinic_a'), 'invoice_voided'::text)$$, 'pembatalan tagihan tercatat di log');

-- Hari berikutnya: nomor mulai lagi dari 001 ---------------------------------------------------------
select tests.set_clock('2026-12-11 17:30:00+00');  -- Sabtu 12 Desember 00.30 WIB
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select lives_ok($$insert into vals select 'inv7', public.create_invoice('eb000000-0000-4000-8000-0000000000e7',
  '[{"name":"Konsultasi","price":100000,"qty":1}]')::text$$, 'tagihan hari berikutnya');
reset role;
select is((select number from public.invoices where id = pg_temp.id('inv7')), 'INV-20261212-001',
  'nomor tagihan mulai lagi dari 001 setiap hari WIB');

-- Siapa membaca tagihan ------------------------------------------------------------------------------
select tests.anon();
select throws_ok($$select id from public.invoices$$, '42501', null, 'tamu: tagihan ditolak');
reset role;
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.invoices$$, 'dokter: nol baris tagihan');
select is_empty($$select id from public.invoice_items$$, 'dokter: nol baris rincian tagihan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select is_empty($$select id from public.invoices$$, 'admin: nol baris tagihan');
select is_empty($$select id from public.invoice_items$$, 'admin: nol baris rincian tagihan');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select set_eq($$select id from public.invoices$$,
  $$values (pg_temp.id('inv1')), (pg_temp.id('inv2')), (pg_temp.id('inv6')), (pg_temp.id('inv1b')), (pg_temp.id('inv7'))$$,
  'klinik membaca semua tagihannya sendiri saja');
select is((select count(r.id)::int from public.invoices i join public.medical_records r on r.appointment_id = i.appointment_id),
  0, 'klinik: sematan tagihan -> rekam medis kosong');
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select is_empty($$select id from public.invoices$$, 'klinik tanpa authenticator: nol baris tagihan');
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select set_eq($$select id from public.invoices$$, $$values (pg_temp.id('inv5'))$$, 'klinik lain hanya membaca tagihannya');
select tests.login(tests.uid('patient_a'));
select set_eq($$select id from public.invoices$$,
  $$values (pg_temp.id('inv1')), (pg_temp.id('inv1b')), (pg_temp.id('inv5')), (pg_temp.id('inv7'))$$,
  'pasien membaca tagihannya di semua klinik');
select is((select count(*)::int from public.invoice_items where invoice_id = pg_temp.id('inv1')), 2,
  'pasien membaca rincian tagihannya');
select tests.login(tests.uid('patient_b'));
select is_empty($$select id from public.invoices where id = pg_temp.id('inv1')$$,
  'pasien lain tidak membaca tagihan pasien A walau menebak id');
select is_empty($$select id from public.invoice_items where invoice_id = pg_temp.id('inv1')$$,
  'pasien lain tidak membaca rincian tagihan pasien A');
select set_eq($$select id from public.invoices$$, $$values (pg_temp.id('inv2'))$$, 'pasien B hanya membaca tagihannya');

-- Klinik dibekukan: nol baris; pasien tetap membaca ---------------------------------------------------
reset role;
update public.clinics set status = 'suspended', status_reason = 'Uji' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is_empty($$select id from public.invoices$$, 'klinik dibekukan: nol baris tagihan');
select throws_ok($$select public.create_invoice('eb000000-0000-4000-8000-0000000000e2', pg_temp.items())$$,
  'P0001', 'forbidden', 'klinik dibekukan tidak bisa membuat tagihan');
select tests.login(tests.uid('patient_a'));
select isnt_empty($$select id from public.invoices where id = pg_temp.id('inv1b')$$,
  'pasien tetap membaca tagihan walau klinik dibekukan');
reset role;
select is((select last_no from public.invoice_counters
  where clinic_id = 'c0000000-0000-4000-8000-00000000000a' and day = '2026-12-11'), 4,
  'penghitung nomor per klinik per hari');

select * from finish();
rollback;
