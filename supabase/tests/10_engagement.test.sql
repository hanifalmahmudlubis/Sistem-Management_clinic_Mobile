-- Favorit, ulasan, laporan penyalahgunaan (spec §10).
begin;
select plan(124);

-- Jumat 11 Desember 2026, 10.00 WIB.
select tests.set_clock('2026-12-11 03:00:00+00');

create temp table vals (k text primary key, v text);
grant select, insert, update on vals to anon, authenticated;
create function pg_temp.id(p_k text) returns uuid language sql stable as $$ select v::uuid from vals where k = p_k $$;
grant execute on function pg_temp.id(text) to anon, authenticated;

-- Pasien ketiga dan klinik ketiga (belum disetujui).
select tests._user('b9000000-0000-4000-8000-000000000003', 'pasien3.ulasan@uji.klinikku.invalid');
select tests._user('b9000000-0000-4000-8000-000000000005', 'pemilik3.ulasan@uji.klinikku.invalid');
update public.profiles set full_name = 'Uji Pasien Tiga', phone = '081200000093', consent_at = now()
where id = 'b9000000-0000-4000-8000-000000000003';
insert into public.clinics (id, owner_id, name, kind, address, district, status)
values ('c0000000-0000-4000-8000-00000000000c', 'b9000000-0000-4000-8000-000000000005', 'Contoh Klinik Uji Gamma',
  'pratama', 'Jl. Contoh Uji No. 3', 'Medan Baru', 'submitted');

-- a1: patient_a selesai hari ini (klinik A); a2: patient_b selesai (klinik A); a3: patient_a belum selesai;
-- a4: patient_a klinik B selesai tepat hari ke-30; a5: patient_a klinik A selesai hari ke-31;
-- a6: pasien ketiga selesai (klinik A); a7: kunjungan langsung tanpa akun.
insert into public.appointments (id, clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
  is_walk_in, status, completed_at)
values
  ('ea000000-0000-4000-8000-0000000000a1', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', false,
   'completed', '2026-12-11 01:20+00'),
  ('ea000000-0000-4000-8000-0000000000a2', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   tests.uid('patient_b'), 'Budi Santoso', '081200000000', '2026-12-11 01:00+00', '2026-12-11 01:15+00', false,
   'completed', '2026-12-11 01:20+00'),
  ('ea000000-0000-4000-8000-0000000000a3', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-12-12 02:00+00', '2026-12-12 02:15+00', false,
   'confirmed', null),
  ('ea000000-0000-4000-8000-0000000000a4', 'c0000000-0000-4000-8000-00000000000b', 'd0000000-0000-4000-8000-000000000003',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-11-11 01:00+00', '2026-11-11 01:30+00', false,
   'completed', '2026-11-10 20:00+00'),  -- 11 Nov 03.00 WIB
  ('ea000000-0000-4000-8000-0000000000a5', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   tests.uid('patient_a'), 'Siti Aminah', '081200000000', '2026-11-10 01:00+00', '2026-11-10 01:15+00', false,
   'completed', '2026-11-09 20:00+00'),  -- 10 Nov 03.00 WIB
  ('ea000000-0000-4000-8000-0000000000a6', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000001',
   'b9000000-0000-4000-8000-000000000003', 'Putri', '081200000000', '2026-12-11 02:00+00', '2026-12-11 02:15+00', false,
   'completed', '2026-12-11 02:20+00'),
  ('ea000000-0000-4000-8000-0000000000a7', 'c0000000-0000-4000-8000-00000000000a', 'd0000000-0000-4000-8000-000000000002',
   null, 'Uji Tanpa Akun', '081200000077', '2026-12-11 02:00+00', '2026-12-11 02:15+00', true,
   'completed', '2026-12-11 02:20+00');

-- Hak dasar --------------------------------------------------------------------------------------------
select is_empty(
  $$select t || ':' || r || ':' || p from unnest(array['public.reviews', 'public.abuse_reports']) t
    cross join unnest(array['anon', 'authenticated']) r
    cross join unnest(array['INSERT', 'UPDATE', 'DELETE', 'TRUNCATE']) p
    where has_table_privilege(r, t, p)$$,
  'ulasan dan laporan tidak bisa ditulis langsung lewat API');
select is_empty(
  $$select r || ':' || c from unnest(array['anon', 'authenticated']) r
    cross join unnest(array['user_id', 'appointment_id', 'created_at']) c
    where has_column_privilege(r, 'public.reviews', c, 'SELECT')$$,
  'identitas pengulas (user_id, appointment_id) dan jam tepat tidak terbaca peran API');
select ok(not has_column_privilege('anon', 'public.reviews', 'hidden_at', 'SELECT'), 'tamu tidak melihat kolom hidden_at');
select ok(not has_column_privilege('authenticated', 'public.abuse_reports', 'reporter_id', 'SELECT'),
  'identitas pelapor tidak terbaca peran API');
select ok(not has_table_privilege('anon', 'public.favorites', 'SELECT') and not has_table_privilege('anon', 'public.abuse_reports', 'SELECT'),
  'tamu tidak punya hak baca favorit dan laporan');
select ok(not has_table_privilege('authenticated', 'public.favorites', 'UPDATE'), 'favorit tidak bisa diubah, hanya ditambah/dihapus');

-- add_review: penolakan -------------------------------------------------------------------------------
select tests.anon();
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 5, 'x')$$, '42501', null,
  'tamu tidak bisa menulis ulasan');
reset role;
select tests.login(tests.uid('patient_b'));
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 5, 'Bagus')$$, 'P0001', 'forbidden',
  'ulasan atas janji orang lain ditolak');
select throws_ok($$select public.add_review(gen_random_uuid(), 5, 'Bagus')$$, 'P0001', 'forbidden',
  'janji yang tidak ada ditolak dengan galat yang sama (tanpa petunjuk)');
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a3', 5, 'Bagus')$$, 'P0001', 'not_completed',
  'janji yang belum selesai tidak bisa diulas');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 0, 'Bagus')$$, 'P0001', 'invalid_rating', 'rating 0 ditolak');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 6, 'Bagus')$$, 'P0001', 'invalid_rating', 'rating 6 ditolak');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', null, 'Bagus')$$, 'P0001', 'invalid_rating', 'rating kosong ditolak');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 5, repeat('a', 1001))$$, 'P0001', 'invalid_review',
  'isi ulasan lebih dari 1000 karakter ditolak');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 5, 'Bagus' || chr(7))$$, 'P0001', 'invalid_review',
  'karakter kontrol ditolak');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a5', 5, 'Bagus')$$, 'P0001', 'review_closed',
  'hari ke-31 sesudah selesai: ulasan ditutup');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a7', 5, 'Bagus')$$, 'P0001', 'forbidden',
  'kunjungan langsung tanpa akun tidak bisa diulas siapa pun');

-- add_review: berhasil ---------------------------------------------------------------------------------
select lives_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 5, '  Dokter ramah dan tepat waktu.  ')$$,
  'pasien menulis ulasan untuk janjinya yang selesai');
select throws_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a1', 4, 'Lagi')$$, 'P0001', 'already_reviewed',
  'satu ulasan per janji');
select lives_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a4', 3, null)$$,
  'hari ke-30 masih boleh (tanpa isi ulasan)');
select tests.login(tests.uid('patient_b'));
select lives_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a2', 4, 'Cukup baik')$$, 'ulasan kedua klinik A');
select tests.login('b9000000-0000-4000-8000-000000000003');
select lives_ok($$select public.add_review('ea000000-0000-4000-8000-0000000000a6', 2, 'Antre lama')$$, 'ulasan ketiga klinik A');
reset role;
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values (3.7::numeric, 3)$$, 'rata-rata (5+4+2)/3 dibulatkan satu desimal, jumlah 3');
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000b'$$,
  $$values (3.0::numeric, 1)$$, 'klinik B: satu ulasan');
select is((select reviewer_name from public.reviews where rating = 5), 'S*** A***', 'nama disamarkan di server dari snapshot nama janji');
select is((select reviewer_name from public.reviews where rating = 2), 'P***', 'nama satu kata disamarkan');
select is((select body from public.reviews where rating = 5), 'Dokter ramah dan tepat waktu.', 'isi dirapikan');
select is((select body from public.reviews where rating = 3), null, 'isi boleh kosong');

-- Tamu membaca ---------------------------------------------------------------------------------------
select tests.anon();
select results_eq(
  $$select reviewer_name, rating, body from public.reviews
    where clinic_id = 'c0000000-0000-4000-8000-00000000000a' order by rating desc$$,
  $$values ('S*** A***'::text, 5, 'Dokter ramah dan tepat waktu.'::text), ('B*** S***', 4, 'Cukup baik'), ('P***', 2, 'Antre lama')$$,
  'tamu membaca ulasan klinik dengan nama samar');
select throws_ok($$select user_id from public.reviews$$, '42501', null, 'tamu tidak bisa memilih user_id');
select throws_ok($$select appointment_id from public.reviews$$, '42501', null, 'tamu tidak bisa memilih appointment_id');
select throws_ok($$select * from public.reviews$$, '42501', null, 'select * ditolak (kolom sensitif)');
select throws_ok($$select id, clinic_id, rating from public.reviews order by created_at$$, '42501', null,
  'tamu tidak bisa mengurutkan menurut jam tepat');
select is((select count(*)::int from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a' and rating_avg = 3.7 and rating_count = 3), 1,
  'tamu melihat rata-rata klinik');
reset role;
select tests.anon();
select throws_ok($$select * from public.my_reviews()$$, '42501', null, 'tamu tidak bisa memanggil my_reviews');
reset role;

-- Pengulas, klinik, dokter -----------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select results_eq($$select appointment_id, rating from public.my_reviews() order by rating$$,
  $$values ('ea000000-0000-4000-8000-0000000000a4'::uuid, 3), ('ea000000-0000-4000-8000-0000000000a1'::uuid, 5)$$,
  'pengulas melihat ulasannya sendiri beserta id janji');
select tests.login(tests.uid('patient_b'));
select is((select count(*)::int from public.my_reviews()), 1, 'pengulas lain hanya melihat ulasannya sendiri');
select throws_ok($$update public.reviews set rating = 1$$, '42501', null, 'pengulas tidak bisa mengubah ulasan langsung');
select throws_ok($$delete from public.reviews$$, '42501', null, 'pengulas tidak bisa menghapus ulasan langsung');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$select user_id from public.reviews$$, '42501', null, 'klinik tidak bisa melihat siapa pengulasnya');
select throws_ok($$update public.clinics set rating_avg = 5, rating_count = 99$$, '42501', null, 'klinik tidak bisa mengubah rating sendiri');
select throws_ok($$update public.reviews set reply = 'x'$$, '42501', null, 'klinik tidak bisa mengubah ulasan langsung');
select is((select count(*)::int from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000a'), 3, 'klinik membaca ulasannya');
select throws_ok($$select public.hide_review((select id from public.reviews where rating = 2), 'Alasan cukup panjang')$$, 'P0001', 'forbidden',
  'klinik tidak bisa menyembunyikan ulasan');

-- reply_review ----------------------------------------------------------------------------------------
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 3), 'Terima kasih')$$, 'P0001', 'forbidden',
  'klinik tidak bisa membalas ulasan klinik lain');
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 2), '   ')$$, 'P0001', 'invalid_reply', 'balasan kosong ditolak');
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 2), repeat('b', 1001))$$, 'P0001', 'invalid_reply',
  'balasan lebih dari 1000 karakter ditolak');
select lives_ok($$select public.reply_review((select id from public.reviews where rating = 2), 'Mohon maaf, kami perbaiki antrean.')$$,
  'klinik membalas ulasan sendiri');
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 2), 'Lagi')$$, 'P0001', 'already_replied',
  'balasan hanya sekali');
select throws_ok($$select public.reply_review(gen_random_uuid(), 'Halo')$$, 'P0001', 'forbidden', 'ulasan yang tidak ada ditolak');
select tests.login(tests.uid('clinic_a'), 'aal1', '{otp}');
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 4), 'Terima kasih')$$, 'P0001', 'forbidden',
  'sesi lemah tidak bisa membalas');
select tests.login(tests.uid('patient_b'));
select throws_ok($$select public.reply_review((select id from public.reviews where rating = 4), 'Terima kasih')$$, 'P0001', 'forbidden',
  'pasien tidak bisa membalas');
reset role;
select is((select reply from public.reviews where rating = 2), 'Mohon maaf, kami perbaiki antrean.', 'balasan tersimpan');
select tests.anon();
select is((select reply from public.reviews where rating = 2), 'Mohon maaf, kami perbaiki antrean.', 'tamu melihat balasan klinik');
reset role;

-- hide_review -----------------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.hide_review((select id from public.reviews where rating = 4), 'Alasan cukup panjang')$$, 'P0001', 'forbidden',
  'pasien tidak bisa menyembunyikan ulasan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.hide_review((select id from public.reviews where rating = 4), 'abc')$$, 'P0001', 'reason_required',
  'alasan minimal 5 karakter');
select throws_ok($$select public.hide_review(gen_random_uuid(), 'Alasan cukup panjang')$$, 'P0001', 'not_found', 'ulasan tidak ada');
select lives_ok($$select public.hide_review((select id from public.reviews where rating = 4), 'Mengandung kata kasar')$$,
  'admin menyembunyikan ulasan dengan alasan');
select throws_ok($$select public.hide_review((select id from public.reviews where rating = 4), 'Mengandung kata kasar')$$, 'P0001',
  'invalid_transition', 'tidak bisa menyembunyikan dua kali');
select is((select count(*)::int from public.reviews where hidden_at is not null), 1, 'admin masih bisa membaca ulasan tersembunyi');
reset role;
insert into vals select 'hid', id from public.reviews where rating = 4;
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values (3.5::numeric, 2)$$, 'rata-rata dihitung ulang tanpa ulasan tersembunyi: (5+2)/2');
select is((select count(*)::int from public.audit_logs where action = 'review_hidden' and reason = 'Mengandung kata kasar'), 1,
  'penyembunyian tercatat satu kali di log');
select tests.anon();
select is((select count(*)::int from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000a'), 2, 'ulasan tersembunyi tidak terbaca tamu');
reset role;
select tests.login(tests.uid('patient_b'));
select is((select count(*)::int from public.reviews where rating = 4), 0, 'ulasan tersembunyi juga tidak terbaca pengulasnya lewat tabel');
select is((select count(*)::int from public.my_reviews() where hidden), 1, 'pengulas diberi tahu lewat my_reviews bahwa ulasannya disembunyikan');
reset role;

-- Favorit -----------------------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select lives_ok($$insert into public.favorites (user_id, clinic_id) values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$,
  'pasien menambah favorit klinik approved');
select throws_ok($$insert into public.favorites (user_id, clinic_id) values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$,
  '23505', null, 'pasangan favorit unik');
select throws_ok($$insert into public.favorites (user_id, clinic_id) values (auth.uid(), 'c0000000-0000-4000-8000-00000000000c')$$,
  '42501', null, 'klinik yang belum disetujui tidak bisa difavoritkan');
select throws_ok($$insert into public.favorites (user_id, clinic_id) values (tests.uid('patient_b'), 'c0000000-0000-4000-8000-00000000000b')$$,
  '42501', null, 'tidak bisa menambah favorit atas nama orang lain');
select results_eq($$select f.clinic_id, c.name from public.favorites f join public.clinics c on c.id = f.clinic_id$$,
  $$values ('c0000000-0000-4000-8000-00000000000a'::uuid, 'Contoh Klinik Uji Alfa'::text)$$, 'daftar favorit memakai kolom katalog');
select tests.login(tests.uid('patient_b'));
select is((select count(*)::int from public.favorites), 0, 'favorit orang lain tidak terbaca');
delete from public.favorites;
select tests.login(tests.uid('patient_a'));
select is((select count(*)::int from public.favorites), 1, 'menghapus favorit orang lain tidak berpengaruh');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select throws_ok($$insert into public.favorites (user_id, clinic_id) values (auth.uid(), 'c0000000-0000-4000-8000-00000000000a')$$,
  '42501', null, 'akun klinik tidak punya favorit');
select tests.anon();
select throws_ok($$select * from public.favorites$$, '42501', null, 'tamu tidak bisa membaca favorit');
reset role;
select tests.login(tests.uid('patient_a'));
delete from public.favorites where clinic_id = 'c0000000-0000-4000-8000-00000000000a';
select is((select count(*)::int from public.favorites), 0, 'pasien menghapus favoritnya sendiri');
reset role;

-- Laporan -----------------------------------------------------------------------------------------------
select tests.anon();
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000a', null, 'Iklan menyesatkan')$$, '42501', null,
  'tamu tidak bisa melapor');
reset role;
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000a', (select id from public.reviews where rating = 2), 'Alasan cukup')$$,
  'P0001', 'invalid_target', 'harus tepat satu sasaran (dua terisi)');
select throws_ok($$select public.report(null, null, 'Alasan cukup')$$, 'P0001', 'invalid_target', 'harus tepat satu sasaran (kosong)');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000a', null, 'abcd')$$, 'P0001', 'invalid_reason', 'alasan minimal 5 karakter');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000a', null, repeat('x', 501))$$, 'P0001', 'invalid_reason',
  'alasan maksimal 500 karakter');
select throws_ok($$select public.report(gen_random_uuid(), null, 'Alasan cukup')$$, 'P0001', 'not_found', 'klinik tidak ada');
select throws_ok($$select public.report(null, pg_temp.id('hid'), 'Alasan cukup')$$, 'P0001', 'not_found',
  'ulasan tersembunyi tidak bisa dilaporkan');
select lives_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Klinik memasang foto palsu')$$, 'pasien melapor klinik');
select lives_ok($$select public.report(null, (select id from public.reviews where rating = 2), 'Ulasan ini menyebut nama saya')$$, 'pasien melapor ulasan');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Laporan yang sama lagi')$$, 'P0001', 'already_reported',
  'laporan terbuka yang sama tidak digandakan');
select is((select count(*)::int from public.abuse_reports), 2, 'pelapor membaca laporannya sendiri');
select is((select count(*)::int from public.abuse_reports where status = 'open' and reporter_ref is not null), 2, 'status terbuka');
select tests.login(tests.uid('patient_b'));
select is((select count(*)::int from public.abuse_reports), 0, 'pelapor lain tidak membaca laporan orang');
select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.abuse_reports), 0, 'klinik tidak membaca laporan');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Alasan cukup')$$, 'P0001', 'forbidden', 'akun klinik tidak bisa melapor');
select tests.login(tests.uid('doctor_a'), 'aal2', '{password,totp}');
select is((select count(*)::int from public.abuse_reports), 0, 'dokter tidak membaca laporan');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Alasan cukup')$$, 'P0001', 'forbidden', 'akun dokter tidak bisa melapor');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Alasan cukup')$$, 'P0001', 'forbidden', 'admin tidak melapor');
select is((select count(*)::int from public.abuse_reports), 2, 'admin membaca semua laporan');
select throws_ok($$select reporter_id from public.abuse_reports$$, '42501', null, 'admin tidak bisa melihat identitas pelapor');
select is((select length(reporter_ref) from public.abuse_reports limit 1), 8, 'admin hanya melihat id pendek pelapor');
select ok(not exists (select 1 from public.profiles where id = tests.uid('patient_a')), 'admin juga tidak bisa membaca profil pelapor');
select is((select r.body from public.abuse_reports ar join public.reviews r on r.id = ar.review_id), 'Antre lama',
  'admin melihat isi ulasan yang dilaporkan');
select tests.anon();
select throws_ok($$select * from public.abuse_reports$$, '42501', null, 'tamu tidak bisa membaca laporan');
reset role;

-- Batas laporan per hari -----------------------------------------------------------------------------
insert into public.abuse_reports (reporter_id, clinic_id, reason, status, created_at)
select tests.uid('patient_b'), 'c0000000-0000-4000-8000-00000000000a', 'Laporan lama ' || g, 'dismissed', '2026-12-11 02:00+00'
from generate_series(1, 9) g;
insert into public.abuse_reports (reporter_id, clinic_id, reason, status, created_at)
values (tests.uid('patient_b'), 'c0000000-0000-4000-8000-00000000000a', 'Kemarin', 'dismissed', '2026-12-10 02:00+00');
select tests.login(tests.uid('patient_b'));
select lives_ok($$select public.report('c0000000-0000-4000-8000-00000000000b', null, 'Laporan ke-10 hari ini')$$,
  'laporan ke-10 pada hari itu masih diterima (laporan kemarin tidak dihitung)');
select throws_ok($$select public.report(null, (select id from public.reviews where rating = 2), 'Laporan ke-11 hari ini')$$, 'P0001', 'too_many_reports',
  'laporan ke-11 pada hari yang sama ditolak');
reset role;

-- resolve_report -----------------------------------------------------------------------------------
select tests.login(tests.uid('patient_a'));
select throws_ok($$select public.resolve_report((select id from public.abuse_reports limit 1), 'dismiss', 'x')$$, 'P0001', 'forbidden',
  'pelapor tidak bisa menutup laporan');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.resolve_report(gen_random_uuid(), 'dismiss', 'tidak ada')$$, 'P0001', 'not_found', 'laporan tidak ada');
select throws_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Klinik memasang foto palsu'), 'ban_user', 'catatan')$$,
  'P0001', 'invalid_action', 'aksi di luar daftar ditolak');
select throws_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Klinik memasang foto palsu'), 'hide_review', 'Alasan cukup panjang')$$,
  'P0001', 'invalid_action', 'sembunyikan ulasan pada laporan klinik ditolak');
select throws_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Klinik memasang foto palsu'), 'suspend_clinic', 'abc')$$,
  'P0001', 'reason_required', 'membekukan butuh alasan minimal 5 karakter');
reset role;
select is((select count(*)::int from public.abuse_reports where reason = 'Klinik memasang foto palsu' and status = 'open'), 1,
  'penolakan tidak mengubah laporan');
create temp table before_log as select count(*)::int as n from public.audit_logs;
grant select on before_log to authenticated;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Ulasan ini menyebut nama saya'), 'dismiss', 'Tidak melanggar')$$,
  'admin menolak laporan');
reset role;
select is((select count(*)::int - (select n from before_log) from public.audit_logs), 1, 'menolak laporan menulis tepat satu baris log');
select is((select status from public.abuse_reports where reason = 'Ulasan ini menyebut nama saya'), 'dismissed', 'status laporan menjadi dismissed');
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select throws_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Ulasan ini menyebut nama saya'), 'dismiss', 'lagi')$$,
  'P0001', 'invalid_transition', 'laporan yang sudah ditutup tidak bisa ditutup lagi');
-- hide_review lewat laporan baru atas ulasan klinik A (rating 2) oleh pasien ketiga
select tests.login('b9000000-0000-4000-8000-000000000003');
select lives_ok($$select public.report(null, (select id from public.reviews where rating = 2), 'Ulasan berisi data pribadi')$$, 'pasien ketiga melapor ulasan');
select tests.login(tests.uid('patient_a'));
select lives_ok($$select public.report(null, (select id from public.reviews where rating = 2), 'Ulasan ini juga mengganggu')$$, 'pelapor kedua pada ulasan yang sama');
reset role;
delete from before_log;
insert into before_log select count(*)::int from public.audit_logs;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Ulasan berisi data pribadi'), 'hide_review', 'Memuat data pribadi')$$,
  'admin menyembunyikan ulasan lewat laporan');
reset role;
select is((select count(*)::int - (select n from before_log) from public.audit_logs), 1, 'menyembunyikan lewat laporan menulis tepat satu baris log');
select is((select count(*)::int from public.reviews where rating = 2 and hidden_at is not null), 1, 'ulasan tersembunyi');
select results_eq($$select rating_avg, rating_count from public.clinics where id = 'c0000000-0000-4000-8000-00000000000a'$$,
  $$values (5.0::numeric, 1)$$, 'rating klinik A dihitung ulang: hanya ulasan 5 yang tersisa');
select is((select count(*)::int from public.abuse_reports where status = 'open' and review_id = (select id from public.reviews where rating = 2)), 0,
  'laporan terbuka lain atas ulasan yang sama ikut ditutup');
-- suspend_clinic lewat laporan
delete from before_log;
insert into before_log select count(*)::int from public.audit_logs;
select tests.login(tests.uid('admin'), 'aal2', '{password,totp}');
select lives_ok($$select public.resolve_report((select id from public.abuse_reports where reason = 'Klinik memasang foto palsu'), 'suspend_clinic', 'Foto palsu terbukti')$$,
  'admin membekukan klinik lewat laporan');
reset role;
select is((select count(*)::int - (select n from before_log) from public.audit_logs), 1, 'membekukan lewat laporan menulis tepat satu baris log');
select is((select status from public.clinics where id = 'c0000000-0000-4000-8000-00000000000b'), 'suspended', 'klinik dibekukan');
select is((select status from public.abuse_reports where reason = 'Klinik memasang foto palsu'), 'actioned', 'laporan ditandai selesai');
select tests.anon();
select is((select count(*)::int from public.reviews where clinic_id = 'c0000000-0000-4000-8000-00000000000b'), 0,
  'ulasan klinik yang dibekukan tidak terbaca tamu');
reset role;

-- Hak eksekusi ----------------------------------------------------------------------------------------
select is_empty(
  $$select p.oid::regprocedure::text from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname in ('add_review', 'reply_review', 'report', 'resolve_report', 'hide_review', 'my_reviews')
      and (has_function_privilege('anon', p.oid, 'EXECUTE') or has_function_privilege('public', p.oid, 'EXECUTE'))$$,
  'fungsi ulasan dan laporan tidak terbuka untuk tamu');

select * from finish();
rollback;
