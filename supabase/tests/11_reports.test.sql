-- Laporan klinik (spec §10): angka cocok dengan data contoh, batas hari WIB, tagihan void dan klinik lain.
begin;
select plan(29);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

-- Klinik A: dokter d1 (Andalas) dan d2 (Andara). Klinik B: d3. Hari WIB 11 Des = 10 Des 17:00Z s.d. 11 Des 17:00Z.
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, completed_at)
values
  ('eb100000-0000-4000-8000-000000000001', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-10 16:45+00', '2026-12-10 16:59+00', false, 'completed', '2026-12-10 16:55+00'),
  ('eb100000-0000-4000-8000-000000000002', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-10 17:00+00', '2026-12-10 17:15+00', false, 'completed', '2026-12-10 17:10+00'),
  ('eb100000-0000-4000-8000-000000000003', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_b'), 'Uji patient_b', '081200000000', '2026-12-11 03:00+00', '2026-12-11 03:15+00', false, 'cancelled', null),
  ('eb100000-0000-4000-8000-000000000004', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_b'), 'Uji patient_b', '081200000000', '2026-12-11 16:30+00', '2026-12-11 16:45+00', false, 'no_show', null),
  ('eb100000-0000-4000-8000-000000000005', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 17:00+00', '2026-12-11 17:15+00', false, 'completed', '2026-12-11 17:10+00'),
  ('eb100000-0000-4000-8000-000000000006', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   null, 'Uji Tanpa Akun', '081200000077', '2026-12-11 02:00+00', '2026-12-11 02:15+00', true, 'completed', '2026-12-11 02:20+00'),
  ('eb100000-0000-4000-8000-000000000007', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 04:00+00', '2026-12-11 04:15+00', false, 'confirmed', null),
  ('eb100000-0000-4000-8000-000000000008', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_b'), 'Uji patient_b', '081200000000', '2026-12-11 05:00+00', '2026-12-11 05:15+00', false, 'completed', '2026-12-11 05:10+00'),
  ('eb100000-0000-4000-8000-000000000009', 'c0000000-0000-4000-8000-00000000000b', 'd0000000-0000-4000-8000-000000000003',
   tests.uid('patient_a'), 'Uji patient_a', '081200000000', '2026-12-11 02:00+00', '2026-12-11 02:30+00', false, 'completed', '2026-12-11 02:40+00'),
  ('eb100000-0000-4000-8000-000000000010', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_b'), 'Uji patient_b', '081200000000', '2026-12-12 01:00+00', '2026-12-12 01:15+00', false, 'completed', '2026-12-12 01:10+00');

insert into public.invoices (clinic_id, appointment_id, patient_id, patient_name, number, status, method, total, void_reason, paid_at)
values
  -- d1: janji 10 Des 23.45 WIB tetapi dibayar 11 Des -> masuk rentang 11 Des menurut paid_at.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000001', tests.uid('patient_a'), 'Uji patient_a',
   'INV-20261211-001', 'paid', 'cash', 50000, null, '2026-12-11 03:00+00'),
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000002', tests.uid('patient_a'), 'Uji patient_a',
   'INV-20261211-002', 'paid', 'qris', 150000, null, '2026-12-11 03:00+00'),
  -- Belum dibayar: tidak dihitung.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000003', tests.uid('patient_b'), 'Uji patient_b',
   'INV-20261211-003', 'unpaid', null, 12345, null, null),
  -- Dibayar 10 Des 23.59.59 WIB -> di luar rentang 11 Des, di dalam rentang 10 Des.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000005', tests.uid('patient_a'), 'Uji patient_a',
   'INV-20261211-004', 'paid', 'cash', 70000, null, '2026-12-10 16:59:59+00'),
  -- d2: dibayar 11 Des 23.59.59 WIB -> dihitung; kunjungan langsung.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000006', null, 'Uji Tanpa Akun',
   'INV-20261211-005', 'paid', 'debit', 20000, null, '2026-12-11 16:59:59+00'),
  -- Void (pernah berstatus dibayar di rentang): tidak dihitung.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000008', tests.uid('patient_b'), 'Uji patient_b',
   'INV-20261211-006', 'void', 'cash', 99999, 'Salah input tarif', '2026-12-11 04:00+00'),
  -- Dibayar tepat 12 Des 00.00 WIB -> di luar rentang 11 Des.
  ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000010', tests.uid('patient_b'), 'Uji patient_b',
   'INV-20261211-007', 'paid', 'cash', 5000, null, '2026-12-11 17:00:00+00'),
  -- Klinik B: tidak pernah masuk laporan klinik A.
  ('c0000000-0000-4000-8000-00000000000b', 'eb100000-0000-4000-8000-000000000009', tests.uid('patient_a'), 'Uji patient_a',
   'INV-20261211-001', 'paid', 'cash', 777000, null, '2026-12-11 03:00+00');

-- Hak eksekusi ---------------------------------------------------------------------------------------
select is_empty(
  $$select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'clinic_report'
      and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('public', p.oid, 'EXECUTE'))$$,
  'laporan klinik tidak terbuka untuk tamu');

-- Angka klinik A, 11 Des ------------------------------------------------------------------------------
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-11', '2026-12-11')$$,
  $$values ('dr. Uji Andalas'::text, 3, 1, 1, 1, 200000::bigint), ('dr. Uji Andara'::text, 3, 2, 0, 0, 20000::bigint)$$,
  'angka per dokter cocok: batas 00.00 WIB, 23.59 WIB, void, unpaid, kunjungan langsung, dan paid_at menentukan pendapatan');
select results_eq($$select doctor_id from public.clinic_report('2026-12-11', '2026-12-11')$$,
  $$values ('d0000000-0000-4000-8000-000000000001'::uuid), ('d0000000-0000-4000-8000-000000000002'::uuid)$$,
  'laporan hanya memuat dokter klinik sendiri');

-- Rentang 10-11 Des
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-10', '2026-12-11')$$,
  $$values ('dr. Uji Andalas'::text, 4, 2, 1, 1, 270000::bigint), ('dr. Uji Andara'::text, 3, 2, 0, 0, 20000::bigint)$$,
  'rentang dua hari: dua ujung termasuk');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-10', '2026-12-10')$$,
  $$values ('dr. Uji Andalas'::text, 1, 1, 0, 0, 70000::bigint), ('dr. Uji Andara'::text, 0, 0, 0, 0, 0::bigint)$$,
  'rentang satu hari 10 Des: janji 23.45 WIB dan bayar 23.59.59 WIB masuk, 00.00 WIB 11 Des tidak');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-12', '2026-12-12')$$,
  $$values ('dr. Uji Andalas'::text, 1, 1, 0, 0, 0::bigint), ('dr. Uji Andara'::text, 1, 1, 0, 0, 5000::bigint)$$,
  'rentang 12 Des: pembayaran tepat 00.00 WIB masuk hari 12');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-20', '2026-12-20')$$,
  $$values ('dr. Uji Andalas'::text, 0, 0, 0, 0, 0::bigint), ('dr. Uji Andara'::text, 0, 0, 0, 0, 0::bigint)$$,
  'tanpa aktivitas: tetap satu baris per dokter dengan angka nol');
select is((select sum(paid_total)::bigint from public.clinic_report('2026-01-01', '2026-12-31')), 295000::bigint,
  'jumlah pendapatan setahun: void, unpaid, dan klinik B tidak dihitung');
select is((select count(*)::int from public.clinic_report('2026-12-11', '2026-12-11') where doctor_id = 'd0000000-0000-4000-8000-000000000003'),
  0, 'dokter klinik lain tidak muncul');

-- Hanya angka agregat
select is((select array_agg(a)::text from (select unnest(proargnames) a from pg_proc where proname = 'clinic_report' and pronamespace = 'public'::regnamespace) t where a not like 'p\_%'),
  '{doctor_id,doctor_name,total,completed,cancelled,no_show,paid_total}', 'kolom hasil hanya angka dan nama dokter');

-- Validasi rentang
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-10')$$, 'P0001', 'invalid_range', 'dari setelah sampai ditolak');
select throws_ok($$select * from public.clinic_report(null, '2026-12-10')$$, 'P0001', 'invalid_range', 'tanggal kosong ditolak');
select throws_ok($$select * from public.clinic_report('2026-12-10', null)$$, 'P0001', 'invalid_range', 'tanggal sampai kosong ditolak');
select throws_ok($$select * from public.clinic_report('-infinity', '2026-12-10')$$, 'P0001', 'invalid_range', 'tanggal tak hingga ditolak');
select throws_ok($$select * from public.clinic_report('2026-12-10', 'infinity')$$, 'P0001', 'invalid_range', 'tanggal tak hingga di ujung akhir ditolak');
select lives_ok($$select * from public.clinic_report('2026-01-01', '2026-12-31')$$, '365 hari diterima');
select lives_ok($$select * from public.clinic_report('2024-01-01', '2024-12-31')$$, '366 hari (tahun kabisat) diterima');
select throws_ok($$select * from public.clinic_report('2024-01-01', '2025-01-01')$$, 'P0001', 'range_too_long', '367 hari ditolak');
select throws_ok($$select * from public.clinic_report('1900-01-01', '2999-12-31')$$, 'P0001', 'range_too_long', 'rentang sangat besar ditolak');

-- Sesi lemah ditolak
select tests.login(tests.uid('clinic_a'), 'aal1', '{password}');
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, 'P0001', 'forbidden', 'klinik tanpa aal2 ditolak');
select tests.login(tests.uid('clinic_a'), 'aal2', '{otp,totp}');
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, 'P0001', 'forbidden', 'klinik tanpa login password ditolak');

-- Klinik B hanya melihat datanya
select tests.login(tests.uid('clinic_b'), 'aal2', '{password,totp}');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-11', '2026-12-11')$$,
  $$values ('drg. Uji Bestari'::text, 1, 1, 0, 0, 777000::bigint)$$, 'klinik B hanya melihat angkanya sendiri');

-- Peran lain dan tamu
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, 'P0001', 'forbidden', 'dokter ditolak');
select tests.login(tests.uid('patient_a'), 'aal1', '{otp}');
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, 'P0001', 'forbidden', 'pasien ditolak');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, 'P0001', 'forbidden', 'admin ditolak');
reset role;
select tests.anon();
select throws_ok($$select * from public.clinic_report('2026-12-11', '2026-12-11')$$, '42501', null, 'tamu tidak bisa memanggil');
reset role;

-- Klinik beku tetap mendapat angkanya
update public.clinics set status = 'suspended', status_reason = 'Uji pembekuan' where id = 'c0000000-0000-4000-8000-00000000000a';
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select doctor_name, total, paid_total from public.clinic_report('2026-12-11', '2026-12-11')$$,
  $$values ('dr. Uji Andalas'::text, 3, 200000::bigint), ('dr. Uji Andara'::text, 3, 20000::bigint)$$,
  'klinik yang dibekukan tetap membaca laporan riwayatnya');
reset role;

-- Tagihan dibatalkan lalu diganti tagihan lunas baru pada janji yang sama: hanya yang lunas dihitung, janji tidak ganda.
-- (Janji ...008 sudah punya tagihan void INV-...006 sebesar 99.999.) Klinik sudah dibekukan di atas, jadi janji
-- terkonfirmasi d2 sudah menjadi dibatalkan (cancelled 1).
insert into public.invoices (clinic_id, appointment_id, patient_id, patient_name, number, status, method, total, void_reason, paid_at)
values ('c0000000-0000-4000-8000-00000000000a', 'eb100000-0000-4000-8000-000000000008', tests.uid('patient_b'), 'Uji patient_b',
  'INV-20261211-008', 'paid', 'cash', 30000, null, '2026-12-11 05:30+00');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select results_eq($$select doctor_name, total, completed, cancelled, no_show, paid_total from public.clinic_report('2026-12-11', '2026-12-11')$$,
  $$values ('dr. Uji Andalas'::text, 3, 1, 1, 1, 200000::bigint), ('dr. Uji Andara'::text, 3, 2, 1, 0, 50000::bigint)$$,
  'void lalu tagihan lunas baru pada janji sama: pendapatan hanya 30.000 yang lunas, jumlah janji tetap');
select is((select sum(paid_total)::bigint from public.clinic_report('2026-01-01', '2026-12-31')), 325000::bigint,
  'jumlah setahun naik tepat 30.000 (tagihan void tetap tidak dihitung)');
reset role;

select * from finish();
rollback;
