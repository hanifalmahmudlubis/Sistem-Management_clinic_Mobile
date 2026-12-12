-- Perbaikan janji temu (review Task 8, putaran 1).
--
-- 1. Jadwal dokter hanya ditulis lewat save_doctor_sessions (atomik); hak tulis langsung dicabut. RPC terbuka untuk
--    klinik milik sendiri berstatus draft/needs_revision/submitted/approved (sesi kuat), tidak untuk rejected/suspended.
-- 2. Dokter nonaktif: janji hari ini dan mendatang dibatalkan ("Dokter tidak lagi praktik"). Akses dokter ke data
--    pasien (janji, keluhan, profil kesehatan, antrean) dan fungsi antrean hanya untuk dokter approved di klinik
--    approved (private.my_active_doctor). private.my_doctor() tetap ada untuk profil dokter sendiri dan, nanti,
--    rekam medis yang ia tulis (Task 9: dokter nonaktif tetap membaca tulisannya).
-- 3. Urutan kunci pembatalan massal sama dengan check_in/call_next: baris dokter dulu (FOR NO KEY UPDATE, urut id),
--    baru baris janji. Lihat catatan urutan kunci di bawah.
-- 4. Pembatas tebakan kode pasien: 10 kode salah per klinik per 10 menit -> too_many_attempts.
-- 5. Izin klinik diperiksa pada tanggal janji.
-- 6. Riwayat janji tidak ikut terhapus bila klinik/dokter/janji dihapus (on delete restrict).
--
-- Urutan kunci yang dipakai semua fungsi janji (mencegah deadlock 40P01):
--   klinik (suspend_clinic: FOR UPDATE; book/reschedule: FOR SHARE)
--   -> dokter (check_in/add_walk_in/call_next/skip_patient/pembatalan massal: FOR NO KEY UPDATE;
--              add_time_off/set_doctor_active/save_doctor_sessions: FOR UPDATE; book/reschedule: FOR KEY SHARE)
--   -> baris janji (FOR UPDATE) -> baris queue_states (refresh_queue).
-- book/reschedule mengunci dokter sebelum klinik, tetapi FOR KEY SHARE tidak bentrok dengan FOR NO KEY UPDATE milik
-- pembekuan, jadi kunci keduanya tidak bisa saling menunggu.

-- 1. Jadwal dokter ----------------------------------------------------------------------------------------
revoke insert, update, delete on public.doctor_sessions from authenticated;
drop policy doctor_sessions_insert_clinic on public.doctor_sessions;
drop policy doctor_sessions_update_clinic on public.doctor_sessions;
drop policy doctor_sessions_delete_clinic on public.doctor_sessions;

create or replace function public.save_doctor_sessions(p_doctor uuid, p_sessions jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.my_application();
  e jsonb;
begin
  if v_clinic is null
     or not exists (select 1 from public.clinics c
                    where c.id = v_clinic and c.status in ('draft', 'needs_revision', 'submitted', 'approved'))
     or not exists (select 1 from public.doctors d where d.id = p_doctor and d.clinic_id = v_clinic for update) then
    perform private.fail('forbidden');
  end if;
  if p_sessions is null or jsonb_typeof(p_sessions) <> 'array' or jsonb_array_length(p_sessions) > 50 then
    perform private.fail('invalid_schedule');
  end if;
  for e in select x from jsonb_array_elements(p_sessions) as t (x) loop
    if jsonb_typeof(e) <> 'object'
       or exists (select 1 from jsonb_object_keys(e) k where k not in ('weekday', 'start', 'end'))
       or jsonb_typeof(e -> 'weekday') is distinct from 'number' or (e ->> 'weekday') !~ '^[1-7]$'
       or jsonb_typeof(e -> 'start') is distinct from 'string'
       or jsonb_typeof(e -> 'end') is distinct from 'string'
       or (e ->> 'start') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or (e ->> 'end') !~ '^([01][0-9]|2[0-3]):[0-5][0-9]$'
       or (e ->> 'start')::time >= (e ->> 'end')::time then
      perform private.fail('invalid_schedule');
    end if;
  end loop;
  if exists (
    with s as (
      select (x ->> 'weekday')::int as w, (x ->> 'start')::time as st, (x ->> 'end')::time as en, ord
      from jsonb_array_elements(p_sessions) with ordinality as t (x, ord))
    select 1 from s a join s b on a.w = b.w and a.ord < b.ord and a.st < b.en and b.st < a.en) then
    perform private.fail('schedule_overlap');
  end if;

  delete from public.doctor_sessions where doctor_id = p_doctor;
  insert into public.doctor_sessions (doctor_id, weekday, start_time, end_time)
  select p_doctor, (x ->> 'weekday')::smallint, (x ->> 'start')::time, (x ->> 'end')::time
  from jsonb_array_elements(p_sessions) as t (x);
end $$;

-- 2. Dokter aktif ------------------------------------------------------------------------------------------
-- Dokter approved di klinik approved, pada sesi kuat. Dokter pending/nonaktif/ditolak atau klinik yang tidak
-- approved tidak mendapat akses ke data pasien.
create function private.my_active_doctor() returns uuid
language sql stable security definer set search_path = '' as $$
  select d.id from public.doctors d join public.clinics c on c.id = d.clinic_id
  where d.user_id = auth.uid() and d.status = 'approved' and c.status = 'approved'
    and private.my_role() = 'doctor'
$$;
revoke all on function private.my_active_doctor() from public, anon, authenticated;
grant execute on function private.my_active_doctor() to authenticated;

drop policy appointments_read_doctor on public.appointments;
create policy appointments_read_doctor on public.appointments for select to authenticated
  using (doctor_id = (select private.my_active_doctor()));

drop policy appointment_notes_read on public.appointment_notes;
create policy appointment_notes_read on public.appointment_notes for select to authenticated
  using (exists (
    select 1 from public.appointments a
    where a.id = appointment_notes.appointment_id
      and (a.patient_id = (select auth.uid())
           or (a.doctor_id = (select private.my_active_doctor())
               and private.health_window_open(a.status, a.completed_at)))));

drop policy health_profiles_read_doctor on public.health_profiles;
create policy health_profiles_read_doctor on public.health_profiles for select to authenticated
  using (exists (
    select 1 from public.appointments a
    where a.patient_id = health_profiles.user_id and a.doctor_id = (select private.my_active_doctor())
      and private.health_window_open(a.status, a.completed_at)));

drop policy queue_states_read on public.queue_states;
create policy queue_states_read on public.queue_states for select to authenticated
  using (doctor_id = (select private.my_active_doctor())
         or exists (select 1 from public.doctors d
                    where d.id = queue_states.doctor_id and d.clinic_id = (select private.my_active_clinic()))
         or exists (select 1 from public.appointments a
                    where a.patient_id = (select auth.uid()) and a.doctor_id = queue_states.doctor_id
                      and private.wib_date(a.starts_at) = queue_states.queue_date));

create or replace function public.call_next() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_doctor uuid := private.my_active_doctor();
  v_id uuid;
begin
  if v_doctor is null then
    perform private.fail('forbidden');
  end if;
  perform 1 from public.doctors where id = v_doctor for no key update;
  if exists (select 1 from public.appointments a
             where a.doctor_id = v_doctor and a.queue_date = private.today() and a.status = 'in_progress') then
    perform private.fail('still_in_progress');
  end if;
  select a.id into v_id from public.appointments a
  where a.doctor_id = v_doctor and a.queue_date = private.today() and a.status = 'checked_in'
  order by a.queue_pos
  limit 1
  for update;
  if v_id is not null then
    update public.appointments set status = 'in_progress' where id = v_id;
  end if;
  return v_id;
end $$;

create or replace function public.skip_patient(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_doctor uuid := private.my_active_doctor();
  a public.appointments;
begin
  if v_doctor is null then
    perform private.fail('forbidden');
  end if;
  perform 1 from public.doctors where id = v_doctor for no key update;
  select * into a from public.appointments
  where id = p_id and doctor_id = v_doctor and queue_date = private.today() for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status not in ('checked_in', 'in_progress') then
    perform private.fail('invalid_transition');
  end if;
  update public.appointments
     set status = 'checked_in', queue_pos = (private.next_queue(v_doctor, a.queue_date)).o_pos
   where id = a.id;
end $$;

-- Dokter menjadi nonaktif (lewat set_doctor_active atau jalur lain): janji hari ini dan mendatang yang masih
-- berjalan dibatalkan, pasien diberi tahu, slot bebas, antrean diperbarui (trigger queue). Hanya saat status
-- berubah menjadi inactive, jadi idempoten. Aktif kembali tidak menghidupkan janji yang batal.
-- Baris dokter sudah terkunci oleh UPDATE pemicunya, jadi urutan kunci tetap dokter -> janji.
create function private.doctors_on_inactive() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record;
begin
  for r in
    select a.id from public.appointments a
    where a.doctor_id = new.id
      and a.status in ('confirmed', 'checked_in', 'in_progress')
      and a.starts_at >= private.wib_ts(private.today(), '00:00')
    order by a.id
    for update
  loop
    perform private.cancel_appointment(r.id, 'Dokter tidak lagi praktik');
  end loop;
  return null;
end $$;

create trigger doctors_on_inactive after update of status on public.doctors
  for each row when (new.status = 'inactive' and old.status is distinct from 'inactive')
  execute function private.doctors_on_inactive();

-- 3. Pembekuan: kunci semua dokter klinik (urut id) sebelum baris janji -------------------------------------
create or replace function private.clinics_on_suspend() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record;
begin
  perform 1 from public.doctors d where d.clinic_id = new.id order by d.id for no key update;
  for r in
    select a.id from public.appointments a
    where a.clinic_id = new.id
      and a.status in ('confirmed', 'checked_in', 'in_progress')
      and a.starts_at >= private.wib_ts(private.today(), '00:00')
    order by a.id
    for update
  loop
    perform private.cancel_appointment(r.id, 'Klinik sedang tidak melayani');
  end loop;
  return null;
end $$;

revoke all on function private.doctors_on_inactive(), private.clinics_on_suspend() from public, anon, authenticated;

-- 4. Pembatas tebakan kode pasien --------------------------------------------------------------------------
create table public.patient_code_attempts (
  id bigint generated always as identity primary key,
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  attempted_at timestamptz not null default now()
);
create index patient_code_attempts_clinic_idx on public.patient_code_attempts (clinic_id, attempted_at);
alter table public.patient_code_attempts enable row level security;
revoke all on table public.patient_code_attempts from anon, authenticated;
revoke all on sequence public.patient_code_attempts_id_seq from anon, authenticated;

-- Pasien datang langsung. Kode pasien salah/kedaluwarsa/terpakai mengembalikan null (bukan raise) agar percobaan
-- tetap tercatat; aplikasi memetakan null ke `patient_code_invalid`. 10 kode salah per klinik dalam 10 menit
-- mengunci pemakaian kode (`too_many_attempts`); penambahan tanpa kode tetap bisa.
create or replace function public.add_walk_in(p_doctor uuid, p_name text, p_phone text, p_patient_code text)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  d public.doctors;
  v_name text := private.clean(p_name);
  v_phone text := regexp_replace(coalesce(p_phone, ''), '[\s\-().]', '', 'g');
  v_code public.patient_codes;
  v_patient uuid;
  q record;
  v_id uuid;
begin
  select * into d from public.doctors where id = p_doctor and clinic_id = v_clinic for no key update;
  if d.id is null then
    perform private.fail('forbidden');
  end if;
  if d.status <> 'approved' then
    perform private.fail('not_bookable');
  end if;
  if v_name is null or char_length(v_name) not between 2 and 100 then
    perform private.fail('invalid_name');
  end if;
  if v_phone !~ '^\+?[0-9]{8,15}$' then
    perform private.fail('invalid_phone');
  end if;
  if private.clean(p_patient_code) is not null then
    perform pg_advisory_xact_lock(hashtext('klinikku.patient_code'), hashtext(v_clinic::text));
    if (select count(*) from public.patient_code_attempts t
        where t.clinic_id = v_clinic and t.attempted_at > private.clock() - interval '10 minutes') >= 10 then
      perform private.fail('too_many_attempts');
    end if;
    select * into v_code from public.patient_codes
    where code_hash = private.invite_hash(p_patient_code) and used_at is null and expires_at > private.clock()
    for update;
    if v_code.id is null then
      insert into public.patient_code_attempts (clinic_id, attempted_at) values (v_clinic, private.clock());
      return null;
    end if;
    update public.patient_codes set used_at = private.clock() where id = v_code.id;
    v_patient := v_code.user_id;
  end if;
  select * into q from private.next_queue(d.id, private.today());
  insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
    is_walk_in, status, queue_no, queue_pos, queue_date, created_at)
  values (v_clinic, d.id, v_patient, v_name, v_phone, private.clock(),
    private.clock() + make_interval(mins => d.slot_minutes), true, 'checked_in', q.o_no, q.o_pos, private.today(),
    private.clock())
  returning id into v_id;
  return v_id;
end $$;

-- Percobaan kode lama ikut dibersihkan setiap malam.
create or replace function private.nightly_cleanup() returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_midnight timestamptz := private.wib_ts(private.today(), '00:00');
begin
  update public.appointments set status = 'no_show'
  where status = 'confirmed' and starts_at < v_midnight;
  update public.appointments set status = 'cancelled', cancel_reason = 'Kunjungan tidak diselesaikan'
  where status = 'checked_in' and queue_date < private.today();
  -- in_progress dibiarkan agar dokter masih bisa mengirim rekam medis.
  delete from public.queue_states where queue_date < private.today();
  delete from public.patient_codes where expires_at < private.clock() - interval '1 day';
  delete from public.patient_code_attempts where attempted_at < private.clock() - interval '1 day';
end $$;

-- 5. Izin klinik pada tanggal janji ------------------------------------------------------------------------
create or replace function private.doctor_bookable(p_doctor uuid, p_date date) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.doctors d
    join public.doctor_licenses l on l.doctor_id = d.id
    join public.clinics c on c.id = d.clinic_id
    where d.id = p_doctor and d.status = 'approved' and private.clinic_bookable(d.clinic_id)
      and l.sip_expires_on >= p_date and c.license_expires_on >= p_date)
$$;

-- 6. Riwayat janji: on delete restrict --------------------------------------------------------------------
alter table public.appointments
  drop constraint appointments_clinic_id_fkey,
  add constraint appointments_clinic_id_fkey foreign key (clinic_id) references public.clinics (id) on delete restrict,
  drop constraint appointments_doctor_id_fkey,
  add constraint appointments_doctor_id_fkey foreign key (doctor_id) references public.doctors (id) on delete restrict;
alter table public.appointment_notes
  drop constraint appointment_notes_appointment_id_fkey,
  add constraint appointment_notes_appointment_id_fkey foreign key (appointment_id)
    references public.appointments (id) on delete restrict;
