-- Batas daftar tarif: panjang nama pada teks asli, karakter kontrol, dan rentang harga.
begin;
select plan(11);

select tests.login(tests.uid('clinic_a'), 'aal2', '{password,totp}');

select lives_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'Cabut gigi', 150000, true)$$,
  'nama dan harga wajar diterima');
select lives_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', repeat('a', 100), 0, true)$$,
  'nama 100 karakter dan harga 0 diterima');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', repeat('b', 101), 1000, true)$$,
  '23514', null, 'nama 101 karakter ditolak');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', repeat(' ', 5000) || 'cc', 1000, true)$$,
  '23514', null, 'nama dengan ribuan spasi di tepi ditolak walau isinya pendek');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'd', 1000, true)$$,
  '23514', null, 'nama 1 karakter ditolak');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', E'Cek\nlab', 1000, true)$$,
  '23514', null, 'nama dengan baris baru ditolak');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'Harga minus', -1, true)$$,
  '23514', null, 'harga minus ditolak');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'Harga besar', 100000001, true)$$,
  '23514', null, 'harga di atas 100.000.000 ditolak');
select lives_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'Harga batas', 100000000, true)$$,
  'harga 100.000.000 diterima');
select throws_ok(
  $$update public.services set name = repeat('e', 101) where name = 'Cabut gigi'$$,
  '23514', null, 'mengubah nama menjadi terlalu panjang ditolak');
select throws_ok(
  $$insert into public.services (clinic_id, name, price, active)
    values ('c0000000-0000-4000-8000-00000000000a', 'Cabut gigi', 1000, true)$$,
  '23505', null, 'nama kembar (tanpa beda huruf besar) ditolak');

select * from finish();
rollback;
