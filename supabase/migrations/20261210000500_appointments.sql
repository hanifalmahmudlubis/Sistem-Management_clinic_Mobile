-- Janji temu dan antrean (spec §8), data kesehatan pasien (spec §5), pembekuan membatalkan janji (spec §7).
--
-- Status janji:
--   confirmed -> checked_in (nomor antrean) -> in_progress -> completed
--   confirmed -> cancelled | no_show;  checked_in -> cancelled
-- Semua perubahan status lewat fungsi di bawah; peran API tidak punya hak tulis ke appointments.
--
-- Data dengan pembaca berbeda disimpan di tabel berbeda (RLS per baris):
--   appointments       nama, telepon, jam, status: pasien ybs., klinik ybs. (approved), dokter ybs.
--   appointment_notes  keluhan: pasien ybs. dan dokter ybs. selama jendela terbuka; bukan klinik, bukan admin.
--   health_profiles    tanggal lahir, jenis kelamin, alergi: sama seperti keluhan.
--   queue_states       hanya nomor antrean (tanpa nama/telepon/id pasien).
-- Jendela dokter: sejak janji dibuat sampai 24 jam setelah selesai; batal atau tidak hadir langsung menutupnya.
--
-- Semua tanggal/jam aturan dihitung di server dalam WIB (Asia/Jakarta, tanpa DST) dari private.clock().

create extension if not exists btree_gist with schema extensions;

-- Tabel ---------------------------------------------------------------------------------------------------
create table public.appointments (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  patient_id uuid references auth.users (id) on delete set null,  -- null: datang langsung tanpa kode pasien
  patient_name text not null check (char_length(patient_name) between 2 and 100),
  patient_phone text check (patient_phone is null or patient_phone ~ '^\+?[0-9]{8,15}$'),
  starts_at timestamptz not null,
  ends_at timestamptz not null,
  is_walk_in boolean not null default false,
  status text not null default 'confirmed'
    check (status in ('confirmed', 'checked_in', 'in_progress', 'completed', 'cancelled', 'no_show')),
  cancel_reason text,
  booking_code text,
  queue_no int,
  queue_date date,
  queue_pos int,  -- urutan giliran; pasien yang dilewati mendapat posisi baru di akhir tanpa ganti nomor
  reschedule_count int not null default 0 check (reschedule_count between 0 and 2),
  completed_at timestamptz,
  created_at timestamptz not null default now(),
  check (ends_at > starts_at),
  check ((queue_no is null) = (queue_date is null) and (queue_no is null) = (queue_pos is null)),
  -- Anti double-booking: rentang jam dokter pada janji aktif tidak boleh bertumpuk (bukan hanya jam mulai).
  constraint appointments_no_overlap exclude using gist (
    doctor_id with =, tstzrange(starts_at, ends_at) with &&)
    where (not is_walk_in and status not in ('cancelled', 'no_show'))
);
create unique index appointments_booking_code_key on public.appointments (booking_code) where booking_code is not null;
create unique index appointments_queue_no_key on public.appointments (doctor_id, queue_date, queue_no)
  where queue_no is not null;
create index appointments_patient_idx on public.appointments (patient_id, starts_at);
create index appointments_clinic_idx on public.appointments (clinic_id, starts_at);
create index appointments_open_idx on public.appointments (starts_at) where status in ('confirmed', 'checked_in');

create table public.appointment_notes (
  appointment_id uuid primary key references public.appointments (id) on delete cascade,
  complaint text check (complaint is null or char_length(complaint) <= 1000)
);

create table public.health_profiles (
  user_id uuid primary key references auth.users (id) on delete cascade,
  birth_date date check (birth_date is null or birth_date >= '1900-01-01'),
  gender text check (gender is null or gender in ('L', 'P')),
  allergies text check (allergies is null or char_length(allergies) <= 500)
);

create table public.doctor_time_off (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  from_date date not null,
  to_date date not null,
  note text check (note is null or char_length(note) <= 200),
  check (to_date >= from_date)
);
create index doctor_time_off_doctor_idx on public.doctor_time_off (doctor_id, from_date);

-- Satu baris per dokter per hari; hanya nomor, tanpa data pasien. Diperbarui trigger di appointments.
create table public.queue_states (
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  queue_date date not null,
  current_no int,
  waiting_nos int[] not null default '{}',
  primary key (doctor_id, queue_date)
);

-- Kode pasien (QR sekali pakai, 10 menit). Hanya hash sha256 yang disimpan.
create table public.patient_codes (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  code_hash text not null unique,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index patient_codes_user_idx on public.patient_codes (user_id);

create table public.notifications (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users (id) on delete cascade,
  title text not null,
  body text not null,
  appointment_id uuid references public.appointments (id) on delete set null,
  read_at timestamptz,
  created_at timestamptz not null default now()
);
create index notifications_user_idx on public.notifications (user_id, created_at desc);

-- Jadwal dokter: sesi pada hari yang sama tidak boleh bertumpuk (bersambung boleh).
alter table public.doctor_sessions add constraint doctor_sessions_no_overlap exclude using gist (
  doctor_id with =, weekday with =,
  tsrange(date '2000-01-01' + start_time, date '2000-01-01' + end_time) with &&);

-- Pembantu ------------------------------------------------------------------------------------------------
create function private.wib_date(p timestamptz) returns date
language sql stable set search_path = '' as $$
  select (p at time zone 'Asia/Jakarta')::date
$$;

create function private.wib_ts(p_date date, p_time time) returns timestamptz
language sql stable set search_path = '' as $$
  select (p_date + p_time) at time zone 'Asia/Jakarta'
$$;

-- Jendela dokter untuk data kesehatan pada satu janji.
create function private.health_window_open(p_status text, p_completed_at timestamptz) returns boolean
language sql stable set search_path = '' as $$
  select p_status in ('confirmed', 'checked_in', 'in_progress')
      or (p_status = 'completed' and p_completed_at > private.clock() - interval '24 hours')
$$;

-- Kode acak dari alfabet tanpa huruf/angka mirip (I, L, O, 0, 1); sampel >= 248 ditolak agar merata.
create function private.random_code(p_len int) returns text
language plpgsql volatile set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  code text := '';
  bytes bytea;
  b int;
begin
  while char_length(code) < p_len loop
    bytes := extensions.gen_random_bytes(16);
    for j in 0..15 loop
      b := get_byte(bytes, j);
      if b < 248 then
        code := code || substr(alphabet, (b % 31) + 1, 1);
        exit when char_length(code) = p_len;
      end if;
    end loop;
  end loop;
  return code;
end $$;

-- Dokter bisa dipesan pada tanggal itu: dokter approved, klinik bisa dipesan (approved + izin berlaku hari ini),
-- SIP masih berlaku pada tanggal janji.
create function private.doctor_bookable(p_doctor uuid, p_date date) returns boolean
language sql stable set search_path = '' as $$
  select exists (
    select 1 from public.doctors d join public.doctor_licenses l on l.doctor_id = d.id
    where d.id = p_doctor and d.status = 'approved' and private.clinic_bookable(d.clinic_id)
      and l.sip_expires_on >= p_date)
$$;

-- Semua slot sah (tanpa melihat janji yang ada): sesi, durasi, cuti, batas 30 hari, jam belum lewat.
create function private.slot_grid(p_doctor uuid, p_date date)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql stable set search_path = '' as $$
  select g.s, g.s + make_interval(mins => d.slot_minutes)
  from public.doctors d
  join public.doctor_sessions ss on ss.doctor_id = d.id and ss.weekday = extract(isodow from p_date)
  cross join lateral generate_series(
    private.wib_ts(p_date, ss.start_time),
    private.wib_ts(p_date, ss.end_time) - make_interval(mins => d.slot_minutes),
    make_interval(mins => d.slot_minutes)) as g (s)
  where d.id = p_doctor
    and private.doctor_bookable(p_doctor, p_date)
    and p_date between private.today() and private.today() + 30
    and not exists (select 1 from public.doctor_time_off t
                    where t.doctor_id = d.id and p_date between t.from_date and t.to_date)
    and g.s > private.clock()
$$;

-- Rentang jam bebas dari janji aktif lain (semantik yang sama dengan appointments_no_overlap).
create function private.slot_free(p_doctor uuid, p_starts timestamptz, p_ends timestamptz, p_except uuid)
returns boolean
language sql stable set search_path = '' as $$
  select not exists (
    select 1 from public.appointments a
    where a.doctor_id = p_doctor and not a.is_walk_in and a.status not in ('cancelled', 'no_show')
      and tstzrange(a.starts_at, a.ends_at) && tstzrange(p_starts, p_ends)
      and a.id is distinct from p_except)
$$;

-- Klinik approved milik pemanggil (sesi kuat), selain itu galat forbidden.
create function private.require_clinic() returns uuid
language plpgsql stable set search_path = '' as $$
declare
  v uuid := private.my_active_clinic();
begin
  if v is null then
    perform private.fail('forbidden');
  end if;
  return v;
end $$;

-- Membatalkan satu janji atas nama klinik/sistem dan memberi tahu pasiennya (bila punya akun).
create function private.cancel_appointment(p_id uuid, p_reason text) returns void
language plpgsql set search_path = '' as $$
declare
  a public.appointments;
  v_doctor text;
begin
  update public.appointments set status = 'cancelled', cancel_reason = p_reason
  where id = p_id
  returning * into a;
  if a.patient_id is not null then
    select d.name into v_doctor from public.doctors d where d.id = a.doctor_id;
    insert into public.notifications (user_id, title, body, appointment_id, created_at)
    values (a.patient_id, 'Janji dibatalkan',
            format('Janji Anda dengan %s pada %s WIB dibatalkan: %s.', v_doctor,
                   to_char(a.starts_at at time zone 'Asia/Jakarta', 'DD-MM-YYYY HH24.MI'), p_reason),
            a.id, private.clock());
  end if;
end $$;

-- Nomor antrean berikutnya untuk dokter pada hari itu (pemanggil sudah mengunci baris dokter).
create function private.next_queue(p_doctor uuid, p_date date, out o_no int, out o_pos int)
language sql stable set search_path = '' as $$
  select coalesce(max(a.queue_no), 0) + 1, coalesce(max(a.queue_pos), 0) + 1
  from public.appointments a where a.doctor_id = p_doctor and a.queue_date = p_date
$$;

-- Menghitung ulang queue_states dari appointments. Baris queue_states dikunci dulu (pernyataan terpisah), lalu
-- dihitung dengan snapshot baru, sehingga dua transaksi serentak tidak saling menimpa dengan data basi.
create function private.refresh_queue(p_doctor uuid, p_date date) returns void
language plpgsql set search_path = '' as $$
begin
  insert into public.queue_states (doctor_id, queue_date) values (p_doctor, p_date) on conflict do nothing;
  perform 1 from public.queue_states q where q.doctor_id = p_doctor and q.queue_date = p_date for update;
  update public.queue_states q set
    current_no = (select a.queue_no from public.appointments a
                  where a.doctor_id = p_doctor and a.queue_date = p_date and a.status = 'in_progress'
                  order by a.queue_pos limit 1),
    waiting_nos = array(select a.queue_no from public.appointments a
                        where a.doctor_id = p_doctor and a.queue_date = p_date and a.status = 'checked_in'
                        order by a.queue_pos)
  where q.doctor_id = p_doctor and q.queue_date = p_date;
end $$;

create function private.appointments_queue_sync() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.queue_date is not null then
    perform private.refresh_queue(new.doctor_id, new.queue_date);
  end if;
  return null;
end $$;

create trigger appointments_queue_sync
  after insert or update of status, queue_no, queue_pos, queue_date on public.appointments
  for each row execute function private.appointments_queue_sync();

-- Pembekuan klinik: janji hari ini dan mendatang yang masih berjalan dibatalkan dan pasien diberi tahu.
-- Aktif kembali tidak menghidupkannya.
create function private.clinics_on_suspend() returns trigger
language plpgsql security definer set search_path = '' as $$
declare
  r record;
begin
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

create trigger clinics_on_suspend after update of status on public.clinics
  for each row when (new.status = 'suspended' and old.status is distinct from 'suspended')
  execute function private.clinics_on_suspend();

-- Pembersihan malam (01.00 WIB) untuk janji hari-hari sebelumnya.
create function private.nightly_cleanup() returns void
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
end $$;

revoke all on function private.wib_date(timestamptz), private.wib_ts(date, time),
  private.health_window_open(text, timestamptz), private.random_code(int), private.doctor_bookable(uuid, date),
  private.slot_grid(uuid, date), private.slot_free(uuid, timestamptz, timestamptz, uuid), private.require_clinic(),
  private.cancel_appointment(uuid, text), private.next_queue(uuid, date), private.refresh_queue(uuid, date),
  private.appointments_queue_sync(), private.clinics_on_suspend(), private.nightly_cleanup()
  from public, anon, authenticated;
-- Dipakai kebijakan RLS atas nama authenticated.
grant execute on function private.wib_date(timestamptz), private.health_window_open(text, timestamptz)
  to authenticated;

-- RLS dan hak ---------------------------------------------------------------------------------------------
alter table public.appointments enable row level security;
alter table public.appointment_notes enable row level security;
alter table public.health_profiles enable row level security;
alter table public.doctor_time_off enable row level security;
alter table public.queue_states enable row level security;
alter table public.patient_codes enable row level security;
alter table public.notifications enable row level security;
revoke all on table public.appointments, public.appointment_notes, public.health_profiles, public.doctor_time_off,
  public.queue_states, public.patient_codes, public.notifications from anon, authenticated;

-- appointments: baca saja; tulis hanya lewat fungsi. Klinik hanya selama approved (dibekukan = nol baris).
grant select on public.appointments to authenticated;
create policy appointments_read_patient on public.appointments for select to authenticated
  using (patient_id = (select auth.uid()));
create policy appointments_read_clinic on public.appointments for select to authenticated
  using (clinic_id = (select private.my_active_clinic()));
create policy appointments_read_doctor on public.appointments for select to authenticated
  using (doctor_id = (select private.my_doctor()));

-- appointment_notes: pasien ybs. (baca/ubah) dan dokter ybs. selama jendela terbuka. Klinik dan admin tidak.
grant select, update (complaint) on public.appointment_notes to authenticated;
create policy appointment_notes_read on public.appointment_notes for select to authenticated
  using (exists (
    select 1 from public.appointments a
    where a.id = appointment_notes.appointment_id
      and (a.patient_id = (select auth.uid())
           or (a.doctor_id = (select private.my_doctor()) and private.health_window_open(a.status, a.completed_at)))));
create policy appointment_notes_update_patient on public.appointment_notes for update to authenticated
  using (exists (select 1 from public.appointments a
                 where a.id = appointment_notes.appointment_id and a.patient_id = (select auth.uid())
                   and a.status in ('confirmed', 'checked_in')))
  with check (exists (select 1 from public.appointments a
                      where a.id = appointment_notes.appointment_id and a.patient_id = (select auth.uid())
                        and a.status in ('confirmed', 'checked_in')));

-- health_profiles: pemilik (baca/ubah) dan dokter ybs. selama jendela salah satu janjinya terbuka.
grant select, insert (user_id, birth_date, gender, allergies), update (birth_date, gender, allergies)
  on public.health_profiles to authenticated;
create policy health_profiles_read_own on public.health_profiles for select to authenticated
  using (user_id = (select auth.uid()));
create policy health_profiles_read_doctor on public.health_profiles for select to authenticated
  using (exists (
    select 1 from public.appointments a
    where a.patient_id = health_profiles.user_id and a.doctor_id = (select private.my_doctor())
      and private.health_window_open(a.status, a.completed_at)));
create policy health_profiles_insert_own on public.health_profiles for insert to authenticated
  with check (user_id = (select auth.uid()) and (select private.my_role()) = 'user');
create policy health_profiles_update_own on public.health_profiles for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- doctor_time_off: klinik pemilik dan dokter ybs.; tulis lewat add_time_off.
grant select on public.doctor_time_off to authenticated;
create policy doctor_time_off_read on public.doctor_time_off for select to authenticated
  using (doctor_id = (select private.my_doctor())
         or exists (select 1 from public.doctors d
                    where d.id = doctor_time_off.doctor_id and d.clinic_id = (select private.my_clinic())));

-- queue_states: dokter ybs., klinik approved, dan pasien yang punya janji pada dokter dan hari itu.
grant select on public.queue_states to authenticated;
create policy queue_states_read on public.queue_states for select to authenticated
  using (doctor_id = (select private.my_doctor())
         or exists (select 1 from public.doctors d
                    where d.id = queue_states.doctor_id and d.clinic_id = (select private.my_active_clinic()))
         or exists (select 1 from public.appointments a
                    where a.patient_id = (select auth.uid()) and a.doctor_id = queue_states.doctor_id
                      and private.wib_date(a.starts_at) = queue_states.queue_date));

-- patient_codes: tanpa hak API sama sekali.

-- notifications: pemilik membaca dan menandai terbaca.
grant select, update (read_at) on public.notifications to authenticated;
create policy notifications_read_own on public.notifications for select to authenticated
  using (user_id = (select auth.uid()));
create policy notifications_update_own on public.notifications for update to authenticated
  using (user_id = (select auth.uid()))
  with check (user_id = (select auth.uid()));

-- Fungsi publik: slot dan jadwal ---------------------------------------------------------------------------

-- Slot kosong satu dokter pada satu tanggal (WIB). Tamu boleh. Hanya jam, tanpa data pasien.
create function public.available_slots(p_doctor uuid, p_date date)
returns table (starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = '' as $$
  select g.starts_at, g.ends_at
  from private.slot_grid(p_doctor, p_date) g
  where private.slot_free(p_doctor, g.starts_at, g.ends_at, null)
  order by g.starts_at
$$;

-- Mengganti seluruh jadwal mingguan dokter sekaligus. p_sessions: [{"weekday":1..7,"start":"HH:MM","end":"HH:MM"}].
-- Hanya klinik approved pemilik dokter (sama seperti add_doctor). Perubahan jadwal tidak membatalkan janji.
create function public.save_doctor_sessions(p_doctor uuid, p_sessions jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.my_active_clinic();
  e jsonb;
begin
  if v_clinic is null or not exists (
       select 1 from public.doctors d where d.id = p_doctor and d.clinic_id = v_clinic for update) then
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

-- Fungsi pasien -------------------------------------------------------------------------------------------

-- Memesan slot. Batas per user (3 janji mendatang, 1 per klinik per hari) diserialkan dengan advisory lock per
-- user; slot dijaga batasan exclusion. Baris dokter/klinik dikunci bersama (key share/share) agar cuti dan
-- pembekuan yang sedang berjalan tidak terlewat.
create function public.book(p_doctor uuid, p_starts_at timestamptz, p_complaint text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_doc public.doctors;
  v_date date := private.wib_date(p_starts_at);
  v_complaint text := nullif(btrim(coalesce(p_complaint, '')), '');
  v_ends timestamptz;
  v_code text;
  v_id uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'user' then
    perform private.fail('forbidden');
  end if;
  select * into v_prof from public.profiles where id = v_uid;
  if v_prof.consent_at is null or v_prof.full_name is null or v_prof.phone is null then
    perform private.fail('forbidden');
  end if;
  if char_length(coalesce(v_complaint, '')) > 1000 then
    perform private.fail('invalid_complaint');
  end if;

  perform pg_advisory_xact_lock(hashtext('klinikku.book'), hashtext(v_uid::text));

  select * into v_doc from public.doctors where id = p_doctor for key share;
  if v_doc.id is not null then
    perform 1 from public.clinics where id = v_doc.clinic_id for share;
  end if;
  if v_doc.id is null or not private.doctor_bookable(p_doctor, coalesce(v_date, private.today())) then
    perform private.fail('not_bookable');
  end if;
  if not exists (select 1 from private.slot_grid(p_doctor, v_date) g where g.starts_at = p_starts_at) then
    perform private.fail('slot_invalid');
  end if;
  v_ends := p_starts_at + make_interval(mins => v_doc.slot_minutes);

  if (select count(*) from public.appointments a
      where a.patient_id = v_uid and not a.is_walk_in
        and a.status in ('confirmed', 'checked_in', 'in_progress') and a.ends_at > private.clock()) >= 3 then
    perform private.fail('limit_active');
  end if;
  if exists (select 1 from public.appointments a
             where a.patient_id = v_uid and not a.is_walk_in and a.clinic_id = v_doc.clinic_id
               and a.status not in ('cancelled', 'no_show') and private.wib_date(a.starts_at) = v_date) then
    perform private.fail('limit_daily');
  end if;
  if not private.slot_free(p_doctor, p_starts_at, v_ends, null) then
    perform private.fail('slot_taken');
  end if;

  loop
    v_code := private.random_code(6);
    exit when not exists (select 1 from public.appointments where booking_code = v_code);
  end loop;
  begin
    insert into public.appointments (clinic_id, doctor_id, patient_id, patient_name, patient_phone, starts_at, ends_at,
      status, booking_code, created_at)
    values (v_doc.clinic_id, p_doctor, v_uid, v_prof.full_name, v_prof.phone, p_starts_at, v_ends,
      'confirmed', v_code, private.clock())
    returning id into v_id;
  exception when exclusion_violation or deadlock_detected then
    -- Dua sisip serentak yang bertumpuk bisa saling menunggu di pemeriksaan exclusion; yang dikorbankan
    -- detektor deadlock juga kalah memperebutkan slot.
    perform private.fail('slot_taken');
  end;
  insert into public.appointment_notes (appointment_id, complaint) values (v_id, v_complaint);
  return v_id;
end $$;

-- Pasien membatalkan janjinya sendiri paling lambat 2 jam sebelum mulai.
create function public.cancel_my_appointment(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  a public.appointments;
begin
  if auth.uid() is null then
    perform private.fail('forbidden');
  end if;
  select * into a from public.appointments where id = p_id and patient_id = auth.uid() for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status <> 'confirmed' or a.is_walk_in then
    perform private.fail('invalid_transition');
  end if;
  if a.starts_at - private.clock() < interval '2 hours' then
    perform private.fail('too_late');
  end if;
  update public.appointments set status = 'cancelled', cancel_reason = 'Dibatalkan pasien' where id = a.id;
end $$;

-- Ubah jadwal pada dokter yang sama, paling lambat 2 jam sebelum mulai, maksimal 2 kali. Slot lama dilepas dan
-- slot baru dikunci dalam satu UPDATE; bila slot baru terisi, janji tidak berubah.
create function public.reschedule(p_id uuid, p_starts_at timestamptz) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  a public.appointments;
  v_doc public.doctors;
  v_date date := private.wib_date(p_starts_at);
  v_ends timestamptz;
begin
  if v_uid is null or private.my_role() is distinct from 'user' then
    perform private.fail('forbidden');
  end if;
  perform pg_advisory_xact_lock(hashtext('klinikku.book'), hashtext(v_uid::text));
  -- Urutan kunci: dokter, klinik, lalu baris janji (sama dengan add_time_off dan suspend_clinic) agar tidak deadlock.
  select * into v_doc from public.doctors
  where id = (select o.doctor_id from public.appointments o where o.id = p_id and o.patient_id = v_uid)
  for key share;
  if v_doc.id is null then
    perform private.fail('not_found');
  end if;
  perform 1 from public.clinics where id = v_doc.clinic_id for share;
  select * into a from public.appointments where id = p_id and patient_id = v_uid for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status <> 'confirmed' or a.is_walk_in then
    perform private.fail('invalid_transition');
  end if;
  if a.starts_at - private.clock() < interval '2 hours' then
    perform private.fail('too_late');
  end if;
  if a.reschedule_count >= 2 then
    perform private.fail('reschedule_limit');
  end if;

  if not private.doctor_bookable(a.doctor_id, coalesce(v_date, private.today())) then
    perform private.fail('not_bookable');
  end if;
  if not exists (select 1 from private.slot_grid(a.doctor_id, v_date) g where g.starts_at = p_starts_at) then
    perform private.fail('slot_invalid');
  end if;
  if exists (select 1 from public.appointments o
             where o.patient_id = v_uid and o.id <> a.id and not o.is_walk_in and o.clinic_id = a.clinic_id
               and o.status not in ('cancelled', 'no_show') and private.wib_date(o.starts_at) = v_date) then
    perform private.fail('limit_daily');
  end if;
  v_ends := p_starts_at + make_interval(mins => v_doc.slot_minutes);
  if not private.slot_free(a.doctor_id, p_starts_at, v_ends, a.id) then
    perform private.fail('slot_taken');
  end if;
  begin
    update public.appointments
       set starts_at = p_starts_at, ends_at = v_ends, reschedule_count = reschedule_count + 1
     where id = a.id;
  exception when exclusion_violation or deadlock_detected then
    perform private.fail('slot_taken');
  end;
end $$;

-- Kode pasien sekali pakai (10 menit) untuk menautkan kunjungan datang langsung ke akun. Kode lama yang belum
-- dipakai dihapus. Kodenya hanya dikembalikan sekali.
create function public.create_patient_code() returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_code text;
begin
  if v_uid is null or private.my_role() is distinct from 'user'
     or not exists (select 1 from public.profiles p where p.id = v_uid and p.consent_at is not null) then
    perform private.fail('forbidden');
  end if;
  delete from public.patient_codes where user_id = v_uid and used_at is null;
  loop
    v_code := private.random_code(8);
    exit when not exists (select 1 from public.patient_codes where code_hash = private.invite_hash(v_code));
  end loop;
  insert into public.patient_codes (user_id, code_hash, expires_at, created_at)
  values (v_uid, private.invite_hash(v_code), private.clock() + interval '10 minutes', private.clock());
  return v_code;
end $$;

-- Fungsi klinik (approved, sesi kuat) ---------------------------------------------------------------------

-- Check-in dengan kode booking pada hari janji; nomor antrean per dokter per hari mulai 1.
create function public.check_in(p_code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  v_code text := upper(regexp_replace(coalesce(p_code, ''), '[\s\-]', '', 'g'));
  a public.appointments;
  q record;
begin
  -- Urutan kunci: dokter lalu baris janji (sama dengan add_time_off) agar tidak deadlock.
  perform 1 from public.doctors d
  where d.id = (select o.doctor_id from public.appointments o
                where o.booking_code = v_code and o.clinic_id = v_clinic and not o.is_walk_in)
  for no key update;
  select * into a from public.appointments
  where booking_code = v_code and clinic_id = v_clinic and not is_walk_in for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status <> 'confirmed' then
    perform private.fail('invalid_transition');
  end if;
  if private.wib_date(a.starts_at) <> private.today() then
    perform private.fail('not_today');
  end if;
  select * into q from private.next_queue(a.doctor_id, private.today());
  update public.appointments
     set status = 'checked_in', queue_no = q.o_no, queue_pos = q.o_pos, queue_date = private.today()
   where id = a.id;
  return a.id;
end $$;

-- Pasien datang langsung: masuk antrean tanpa mengambil slot. Hanya kode pasien yang menautkan ke akun;
-- nama/telepon yang sama tidak pernah menautkan otomatis.
create function public.add_walk_in(p_doctor uuid, p_name text, p_phone text, p_patient_code text) returns uuid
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
    select * into v_code from public.patient_codes
    where code_hash = private.invite_hash(p_patient_code) and used_at is null and expires_at > private.clock()
    for update;
    if v_code.id is null then
      perform private.fail('patient_code_invalid');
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

create function public.clinic_cancel(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  v_reason text := private.clean(p_reason);
  a public.appointments;
begin
  select * into a from public.appointments where id = p_id and clinic_id = v_clinic for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if v_reason is null then
    perform private.fail('reason_required');
  end if;
  if char_length(v_reason) > 300 then
    perform private.fail('invalid_payload');
  end if;
  if a.status not in ('confirmed', 'checked_in') then
    perform private.fail('invalid_transition');
  end if;
  perform private.cancel_appointment(a.id, v_reason);
end $$;

-- Tidak hadir: janji terkonfirmasi yang belum check-in, mulai 30 menit setelah jam janji.
create function public.mark_no_show(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  a public.appointments;
begin
  select * into a from public.appointments where id = p_id and clinic_id = v_clinic for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status <> 'confirmed' or a.is_walk_in then
    perform private.fail('invalid_transition');
  end if;
  if private.clock() < a.starts_at + interval '30 minutes' then
    perform private.fail('too_early');
  end if;
  update public.appointments set status = 'no_show' where id = a.id;
end $$;

-- Janji dokter yang bentrok dengan rentang cuti (tanggal WIB), untuk dikonfirmasi klinik.
create function public.time_off_conflicts(p_doctor uuid, p_from date, p_to date)
returns table (id uuid, starts_at timestamptz, patient_name text, patient_phone text, status text)
language plpgsql stable security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
begin
  if not exists (select 1 from public.doctors d where d.id = p_doctor and d.clinic_id = v_clinic) then
    perform private.fail('forbidden');
  end if;
  return query
    select a.id, a.starts_at, a.patient_name, a.patient_phone, a.status
    from public.appointments a
    where a.doctor_id = p_doctor and a.status in ('confirmed', 'checked_in')
      and private.wib_date(a.starts_at) between p_from and p_to
    order by a.starts_at;
end $$;

-- Cuti dokter. Bila ada janji bentrok, gagal `has_conflicts` kecuali p_cancel_conflicts = true, yang
-- membatalkannya dengan alasan "Dokter cuti" dan memberi tahu pasien.
create function public.add_time_off(p_doctor uuid, p_from date, p_to date, p_note text, p_cancel_conflicts boolean)
returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  v_note text := private.clean(p_note);
  r record;
  v_any boolean := false;
  v_id uuid;
begin
  -- Kunci penuh baris dokter: booking yang sedang berjalan (key share) selesai dulu atau menunggu.
  if not exists (select 1 from public.doctors d where d.id = p_doctor and d.clinic_id = v_clinic for update) then
    perform private.fail('forbidden');
  end if;
  if p_from is null or p_to is null or p_to < p_from or p_from < private.today()
     or p_to > private.today() + 366 then
    perform private.fail('invalid_date');
  end if;
  if char_length(coalesce(v_note, '')) > 200 then
    perform private.fail('invalid_payload');
  end if;
  for r in
    select a.id from public.appointments a
    where a.doctor_id = p_doctor and a.status in ('confirmed', 'checked_in')
      and private.wib_date(a.starts_at) between p_from and p_to
    order by a.id
    for update
  loop
    if p_cancel_conflicts is not true then
      perform private.fail('has_conflicts');
    end if;
    perform private.cancel_appointment(r.id, 'Dokter cuti');
  end loop;
  insert into public.doctor_time_off (doctor_id, from_date, to_date, note)
  values (p_doctor, p_from, p_to, v_note)
  returning id into v_id;
  return v_id;
end $$;

-- Fungsi dokter -------------------------------------------------------------------------------------------

-- Memanggil pasien berikutnya (giliran terdepan) pada antrean hari ini. null bila antrean kosong.
create function public.call_next() returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_doctor uuid := private.my_doctor();
  v_id uuid;
begin
  if v_doctor is null or not exists (
       select 1 from public.doctors d join public.clinics c on c.id = d.clinic_id
       where d.id = v_doctor and c.status = 'approved') then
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

-- Melewati pasien yang tidak ada di tempat: kembali menunggu di akhir giliran dengan nomor yang sama.
create function public.skip_patient(p_id uuid) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_doctor uuid := private.my_doctor();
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

-- Hak eksekusi --------------------------------------------------------------------------------------------
revoke all on function public.available_slots(uuid, date), public.save_doctor_sessions(uuid, jsonb),
  public.book(uuid, timestamptz, text), public.cancel_my_appointment(uuid), public.reschedule(uuid, timestamptz),
  public.create_patient_code(), public.check_in(text), public.add_walk_in(uuid, text, text, text),
  public.clinic_cancel(uuid, text), public.mark_no_show(uuid), public.time_off_conflicts(uuid, date, date),
  public.add_time_off(uuid, date, date, text, boolean), public.call_next(), public.skip_patient(uuid)
  from public, anon, authenticated;
grant execute on function public.available_slots(uuid, date) to anon, authenticated;
grant execute on function public.save_doctor_sessions(uuid, jsonb),
  public.book(uuid, timestamptz, text), public.cancel_my_appointment(uuid), public.reschedule(uuid, timestamptz),
  public.create_patient_code(), public.check_in(text), public.add_walk_in(uuid, text, text, text),
  public.clinic_cancel(uuid, text), public.mark_no_show(uuid), public.time_off_conflicts(uuid, date, date),
  public.add_time_off(uuid, date, date, text, boolean), public.call_next(), public.skip_patient(uuid)
  to authenticated;

-- Realtime: janji, antrean, dan notifikasi (RLS tetap berlaku untuk pelanggan) -------------------------
do $$
begin
  if exists (select 1 from pg_publication where pubname = 'supabase_realtime') then
    alter publication supabase_realtime add table public.appointments, public.queue_states, public.notifications;
  end if;
end $$;

-- pg_cron (tersedia di paket gratis Supabase): pembersihan setiap 01.00 WIB = 18.00 UTC (cron.timezone = GMT).
-- Pekerjaan berjalan sebagai postgres; skema cron tidak terbuka untuk anon/authenticated.
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('klinikku-nightly-cleanup', '0 18 * * *', 'select private.nightly_cleanup()');
