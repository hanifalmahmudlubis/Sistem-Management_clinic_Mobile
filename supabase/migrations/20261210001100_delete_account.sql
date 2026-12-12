-- Hapus akun pasien (spec §5, §10) dan menyembunyikan entri direktori atas permintaan.
--
-- delete_my_account() hanya untuk peran `user`. Dalam SATU transaksi:
--   1. janji mendatang (confirmed/checked_in/in_progress, mulai >= sekarang) dibatalkan lewat
--      private.cancel_appointment (slot kosong, antrean diperbarui lewat trigger yang sama);
--   2. nama/telepon pada semua janji dan tagihan pasien menjadi 'Akun dihapus' / null, patient_id null, keluhan
--      dikosongkan;
--   3. ulasan dihapus dan rating klinik terkait dihitung ulang (kunci klinik dulu, lalu ulasan);
--   4. favorit, data kesehatan, kode pasien, notifikasi, laporan, percobaan undangan, profil, dan akun login hilang
--      lewat FK cascade dan penghapusan baris auth.users;
--   5. rekam medis dan catatan tambahan TETAP pada dokter penulis dengan nama saat kunjungan (FK set null hanya
--      mengosongkan patient_id, sehingga pasien lama dan akun baru dengan email sama tidak bisa membacanya).
-- Akun yang memiliki klinik (apa pun statusnya), terhubung sebagai dokter, atau pernah menulis rekam medis ditolak
-- `account_in_use`; akun mitra (clinic/doctor/admin) ditolak `forbidden` dan diarahkan menghubungi admin.
--
-- Log: satu baris `account_deleted` TANPA pelaku dan tanpa id akun (private.log mengisi pelaku dari sesi, jadi baris
-- ditulis langsung), agar tidak ada pengenal yang tersisa.
--
-- Urutan kunci (sama dengan book/reschedule/add_time_off): advisory per pengguna, dokter, klinik, baris janji.

-- Tagihan: patient_name boleh berubah menjadi 'Akun dihapus' HANYA bersama patient_id menjadi null (penghapusan akun).
create or replace function private.invoices_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE'
     and (new.id, new.clinic_id, new.appointment_id, new.number, new.total, new.created_at)
         is not distinct from (old.id, old.clinic_id, old.appointment_id, old.number, old.total, old.created_at)
     and (new.patient_name is not distinct from old.patient_name
          or (new.patient_name = 'Akun dihapus' and new.patient_id is null and old.patient_id is not null))
     and (new.patient_id is not distinct from old.patient_id or new.patient_id is null) then
    if old.status = 'unpaid' and new.status = 'paid' then
      return new;
    elsif old.status in ('unpaid', 'paid') and new.status = 'void'
          and (new.method, new.paid_at) is not distinct from (old.method, old.paid_at) then
      return new;
    elsif new.status = old.status
          and (new.method, new.paid_at, new.void_reason) is not distinct from (old.method, old.paid_at, old.void_reason) then
      return new;
    end if;
  end if;
  raise exception using errcode = 'P0001', message = 'forbidden';
end $$;

create function public.delete_my_account() returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_role text;
  r record;
  v_clinics uuid[];
begin
  if v_uid is null then
    perform private.fail('forbidden');
  end if;
  -- Peran asli pada profil (bukan my_role()): akun mitra tanpa sesi kuat pun tetap ditolak. Profil hilang
  -- (token lama setelah dihapus) = forbidden.
  select p.role into v_role from public.profiles p where p.id = v_uid;
  if v_role is distinct from 'user' then
    perform private.fail('forbidden');
  end if;

  -- Serial dengan book/reschedule milik pengguna yang sama, lalu kunci profil (dua penghapusan serentak: yang
  -- kedua menemukan profil hilang dan ditolak).
  perform pg_advisory_xact_lock(hashtext('klinikku.book'), hashtext(v_uid::text));
  perform 1 from public.profiles p where p.id = v_uid for update;
  if not found then
    perform private.fail('forbidden');
  end if;

  if exists (select 1 from public.clinics c where c.owner_id = v_uid)
     or exists (select 1 from public.doctors d where d.user_id = v_uid)
     or exists (select 1 from public.medical_records m where m.author_id = v_uid)
     or exists (select 1 from public.record_addenda x where x.author_id = v_uid) then
    perform private.fail('account_in_use');
  end if;

  -- Kode pasien dihapus lebih dulu: kunjungan langsung yang sedang menautkan kode ini selesai dulu (kunci baris),
  -- dan sesudahnya kode tidak bisa dipakai lagi.
  delete from public.patient_codes where user_id = v_uid;

  -- Kunci: dokter (key share), klinik (update; juga untuk hitung ulang rating), lalu baris janji.
  perform 1 from public.doctors d
  where d.id in (select a.doctor_id from public.appointments a where a.patient_id = v_uid)
  order by d.id for key share;
  perform 1 from public.clinics c
  where c.id in (select a.clinic_id from public.appointments a where a.patient_id = v_uid
                 union select rv.clinic_id from public.reviews rv where rv.user_id = v_uid)
  order by c.id for update;

  for r in
    select a.id from public.appointments a
    where a.patient_id = v_uid and a.status in ('confirmed', 'checked_in', 'in_progress')
      and a.starts_at >= private.clock()
    order by a.id
    for update
  loop
    perform private.cancel_appointment(r.id, 'Akun pasien dihapus');
  end loop;

  update public.appointment_notes n set complaint = null
  from public.appointments a where a.id = n.appointment_id and a.patient_id = v_uid and n.complaint is not null;
  update public.appointments set patient_name = 'Akun dihapus', patient_phone = null, patient_id = null
  where patient_id = v_uid;
  update public.invoices set patient_name = 'Akun dihapus', patient_id = null where patient_id = v_uid;

  -- Ulasan: klinik sudah terkunci di atas (urutan klinik lalu ulasan, sama dengan add_review/hide_review_core).
  -- Klinik yang ulasannya dihapus dihitung ulang dalam transaksi yang sama.
  select coalesce(array_agg(distinct rv.clinic_id order by rv.clinic_id), '{}') into v_clinics
  from public.reviews rv where rv.user_id = v_uid;
  delete from public.reviews where user_id = v_uid;
  for r in select u.c from unnest(v_clinics) as u (c) loop
    perform private.recompute_rating(r.c);
  end loop;

  -- Sisanya (favorit, data kesehatan, notifikasi, laporan, percobaan undangan, profil) lewat FK cascade; rekam
  -- medis dan tagihan hanya kehilangan patient_id (sudah null untuk tagihan).
  delete from auth.users where id = v_uid;

  insert into public.audit_logs (actor_id, action, target, target_id, reason, created_at)
  values (null, 'account_deleted', 'account', null, null, private.clock());
end $$;

revoke all on function public.delete_my_account() from public, anon, authenticated;
grant execute on function public.delete_my_account() to authenticated;

-- Direktori: sembunyikan entri atas permintaan ------------------------------------------------------------------
-- claimed_by tidak cocok (FK ke klinik), jadi entri disembunyikan lewat kolom sendiri. Tamu dan pengguna tidak
-- membaca entri tersembunyi; admin tetap melihat semuanya.
alter table public.directory_clinics add column hidden_at timestamptz;

drop policy directory_clinics_read_public on public.directory_clinics;
create policy directory_clinics_read_public on public.directory_clinics for select to anon, authenticated
  using (claimed_by is null and hidden_at is null);

create function public.hide_directory_clinic(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_reason text := private.clean(p_reason);
  d public.directory_clinics;
begin
  perform private.require_admin();
  if v_reason is null or char_length(v_reason) < 5 or char_length(v_reason) > 500 then
    perform private.fail('reason_required');
  end if;
  select * into d from public.directory_clinics where id = p_id for update;
  if d.id is null then
    perform private.fail('not_found');
  end if;
  if d.hidden_at is not null then
    perform private.fail('invalid_transition');
  end if;
  update public.directory_clinics set hidden_at = private.clock() where id = d.id;
  perform private.log('directory_hidden', 'directory', d.id, v_reason);
end $$;

revoke all on function public.hide_directory_clinic(uuid, text) from public, anon, authenticated;
grant execute on function public.hide_directory_clinic(uuid, text) to authenticated;
