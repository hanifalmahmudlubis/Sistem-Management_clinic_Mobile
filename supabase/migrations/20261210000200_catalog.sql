-- Katalog: spesialisasi, klinik, izin, dokter, jadwal, direktori OSM, dan pencarian.
--
-- Kolom yang tidak bisa diubah langsung oleh klinik/dokter (status, status_reason, rating_*, owner_id,
-- license_expires_on, name, address, district, data izin, baris dokter) hanya berubah lewat fungsi
-- database pada task berikutnya.
--
-- Catatan untuk aplikasi: clinics.owner_id dan doctors.user_id tidak diberikan ke anon/authenticated,
-- jadi PostgREST `select=*` pada kedua tabel itu ditolak. Sebutkan kolomnya satu per satu.

create domain public.medan_district as text check (value in (
  'Medan Amplas', 'Medan Area', 'Medan Barat', 'Medan Baru', 'Medan Belawan', 'Medan Deli', 'Medan Denai',
  'Medan Helvetia', 'Medan Johor', 'Medan Kota', 'Medan Labuhan', 'Medan Maimun', 'Medan Marelan',
  'Medan Perjuangan', 'Medan Petisah', 'Medan Polonia', 'Medan Selayang', 'Medan Sunggal', 'Medan Tembung',
  'Medan Timur', 'Medan Tuntungan'));

-- Spesialisasi -------------------------------------------------------------------------------------------
create table public.specialties (
  id int generated always as identity primary key,
  name text not null unique check (char_length(btrim(name)) between 2 and 60)
);
alter table public.specialties enable row level security;
revoke all on table public.specialties from anon, authenticated;
revoke all on sequence public.specialties_id_seq from anon, authenticated;
grant select on table public.specialties to anon, authenticated;
create policy specialties_read on public.specialties for select to anon, authenticated using (true);

-- Klinik -------------------------------------------------------------------------------------------------
-- opening_hours: {"1": [["08:00","12:00"], ["13:00","17:00"]], ...}; kunci = hari ISO (1 = Senin, 7 = Minggu),
-- nilai = daftar rentang jam WIB. Hari tanpa kunci atau dengan daftar kosong berarti tutup.
create table public.clinics (
  id uuid primary key default gen_random_uuid(),
  owner_id uuid not null unique references auth.users (id) on delete restrict,
  name text not null check (char_length(btrim(name)) between 3 and 120),
  kind text not null check (kind in ('pratama', 'utama')),
  address text not null check (char_length(btrim(address)) between 5 and 300),
  district public.medan_district not null,
  lat double precision check (lat between -90 and 90),
  lng double precision check (lng between -180 and 180),
  phone text check (phone is null or phone ~ '^\+?[0-9]{6,15}$'),
  description text check (description is null or char_length(description) <= 2000),
  -- Mode strict + silent: bentuk yang salah membuat salah satu pemeriksaan bernilai true, jadi ditolak.
  opening_hours jsonb not null default '{}' check (
    jsonb_typeof(opening_hours) = 'object'
    and not jsonb_path_exists(opening_hours,
      'strict $.keyvalue() ? (!(@.key like_regex "^[1-7]$") || @.value.type() != "array")', '{}', true)
    and not jsonb_path_exists(opening_hours,
      'strict $.*[*] ? (@.type() != "array" || @.size() != 2 || @[0] >= @[1])', '{}', true)
    and not jsonb_path_exists(opening_hours,
      'strict $.*[*][*] ? (@.type() != "string" || !(@ like_regex "^([01][0-9]|2[0-3]):[0-5][0-9]$"))',
      '{}', true)),
  status text not null default 'draft'
    check (status in ('draft', 'submitted', 'needs_revision', 'approved', 'rejected', 'suspended')),
  status_reason text,
  license_expires_on date,
  rating_avg numeric(3, 2) not null default 0 check (rating_avg between 0 and 5),
  rating_count int not null default 0 check (rating_count >= 0)
);
create index clinics_status_idx on public.clinics (status, license_expires_on);

-- Data izin klinik: hanya pemilik klinik dan admin.
create table public.clinic_licenses (
  clinic_id uuid primary key references public.clinics (id) on delete cascade,
  license_no text,
  nib text check (nib is null or nib ~ '^[0-9]{13}$'),
  pj_name text,
  pj_sip text,
  pj_sip_expires_on date,
  contact_name text,
  contact_phone text check (contact_phone is null or contact_phone ~ '^\+?[0-9]{8,15}$'),
  declared_at timestamptz
);

-- Dokter -------------------------------------------------------------------------------------------------
create table public.doctors (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  user_id uuid unique references auth.users (id) on delete set null,
  name text not null check (char_length(btrim(name)) between 3 and 120),
  specialty_id int not null references public.specialties (id),
  fee int not null default 0 check (fee >= 0),
  slot_minutes int not null default 15 check (slot_minutes between 5 and 120),
  bio text check (bio is null or char_length(bio) <= 2000),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected', 'inactive')),
  status_reason text
);
create index doctors_clinic_idx on public.doctors (clinic_id);
create index doctors_specialty_idx on public.doctors (specialty_id);

create table public.doctor_licenses (
  doctor_id uuid primary key references public.doctors (id) on delete cascade,
  email text,
  sip text,
  sip_expires_on date
);

-- weekday: hari ISO (1 = Senin, 7 = Minggu); jam WIB.
create table public.doctor_sessions (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  weekday smallint not null check (weekday between 1 and 7),
  start_time time not null,
  end_time time not null,
  check (end_time > start_time)
);
create index doctor_sessions_doctor_idx on public.doctor_sessions (doctor_id, weekday);

-- Direktori OSM (diimpor sekali; "Belum bergabung"). claimed_by terisi saat klinik terkait disetujui.
create table public.directory_clinics (
  id uuid primary key default gen_random_uuid(),
  osm_id bigint not null unique,
  name text not null,
  lat double precision not null check (lat between -90 and 90),
  lng double precision not null check (lng between -180 and 180),
  district public.medan_district,
  claimed_by uuid references public.clinics (id) on delete set null
);

-- Pembantu akses -----------------------------------------------------------------------------------------
create function private.my_clinic() returns uuid
language sql stable security definer set search_path = '' as $$
  select c.id from public.clinics c
  where c.owner_id = auth.uid() and private.my_role() = 'clinic'
$$;

create function private.my_active_clinic() returns uuid
language sql stable security definer set search_path = '' as $$
  select c.id from public.clinics c
  where c.owner_id = auth.uid() and c.status = 'approved' and private.my_role() = 'clinic'
$$;

create function private.my_doctor() returns uuid
language sql stable security definer set search_path = '' as $$
  select d.id from public.doctors d
  where d.user_id = auth.uid() and private.my_role() = 'doctor'
$$;

create function private.clinic_bookable(p_clinic uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (
    select 1 from public.clinics c
    where c.id = p_clinic and c.status = 'approved' and c.license_expires_on >= private.today())
$$;

revoke all on function private.my_clinic(), private.my_active_clinic(), private.my_doctor(),
  private.clinic_bookable(uuid) from public, anon, authenticated;
grant execute on function private.my_clinic(), private.my_active_clinic(), private.my_doctor(),
  private.clinic_bookable(uuid) to anon, authenticated;

-- RLS dan hak kolom --------------------------------------------------------------------------------------
alter table public.clinics enable row level security;
alter table public.clinic_licenses enable row level security;
alter table public.doctors enable row level security;
alter table public.doctor_licenses enable row level security;
alter table public.doctor_sessions enable row level security;
alter table public.directory_clinics enable row level security;

revoke all on table public.clinics, public.clinic_licenses, public.doctors, public.doctor_licenses,
  public.doctor_sessions, public.directory_clinics from anon, authenticated;

-- clinics: semua kolom kecuali owner_id. Klinik approved hanya mengubah kolom bebas.
grant select (id, name, kind, address, district, lat, lng, phone, description, opening_hours, status,
  status_reason, license_expires_on, rating_avg, rating_count) on public.clinics to anon, authenticated;
grant update (phone, description, opening_hours, lat, lng) on public.clinics to authenticated;

create policy clinics_read_public on public.clinics for select to anon, authenticated
  using (status = 'approved' and license_expires_on >= (select private.today()));
create policy clinics_read_owner on public.clinics for select to authenticated
  using (id = (select private.my_clinic()));
create policy clinics_read_admin on public.clinics for select to authenticated
  using ((select private.my_role()) = 'admin');
create policy clinics_update_owner on public.clinics for update to authenticated
  using (id = (select private.my_active_clinic()))
  with check (id = (select private.my_active_clinic()));

-- clinic_licenses: baca pemilik dan admin; tulis hanya lewat fungsi.
grant select on public.clinic_licenses to authenticated;
create policy clinic_licenses_read on public.clinic_licenses for select to authenticated
  using (clinic_id = (select private.my_clinic()) or (select private.my_role()) = 'admin');

-- doctors: semua kolom kecuali user_id; tulis hanya lewat fungsi.
grant select (id, clinic_id, name, specialty_id, fee, slot_minutes, bio, status, status_reason)
  on public.doctors to anon, authenticated;
create policy doctors_read_public on public.doctors for select to anon, authenticated
  using (status = 'approved' and private.clinic_bookable(clinic_id));
create policy doctors_read_member on public.doctors for select to authenticated
  using (clinic_id = (select private.my_clinic()) or id = (select private.my_doctor())
         or (select private.my_role()) = 'admin');

-- doctor_licenses: klinik pemilik, dokter ybs., admin.
grant select on public.doctor_licenses to authenticated;
create policy doctor_licenses_read on public.doctor_licenses for select to authenticated
  using (doctor_id = (select private.my_doctor())
         or (select private.my_role()) = 'admin'
         or exists (select 1 from public.doctors d
                    where d.id = doctor_id and d.clinic_id = (select private.my_clinic())));

-- doctor_sessions: publik untuk dokter yang tampil; klinik approved mengelola jadwal dokternya.
grant select on public.doctor_sessions to anon, authenticated;
grant insert (doctor_id, weekday, start_time, end_time), update (weekday, start_time, end_time), delete
  on public.doctor_sessions to authenticated;
create policy doctor_sessions_read_public on public.doctor_sessions for select to anon, authenticated
  using (exists (select 1 from public.doctors d
                 where d.id = doctor_id and d.status = 'approved' and private.clinic_bookable(d.clinic_id)));
create policy doctor_sessions_read_member on public.doctor_sessions for select to authenticated
  using (doctor_id = (select private.my_doctor())
         or (select private.my_role()) = 'admin'
         or exists (select 1 from public.doctors d
                    where d.id = doctor_id and d.clinic_id = (select private.my_clinic())));
create policy doctor_sessions_insert_clinic on public.doctor_sessions for insert to authenticated
  with check (exists (select 1 from public.doctors d
                      where d.id = doctor_id and d.clinic_id = (select private.my_active_clinic())));
create policy doctor_sessions_update_clinic on public.doctor_sessions for update to authenticated
  using (exists (select 1 from public.doctors d
                 where d.id = doctor_id and d.clinic_id = (select private.my_active_clinic())))
  with check (exists (select 1 from public.doctors d
                      where d.id = doctor_id and d.clinic_id = (select private.my_active_clinic())));
create policy doctor_sessions_delete_clinic on public.doctor_sessions for delete to authenticated
  using (exists (select 1 from public.doctors d
                 where d.id = doctor_id and d.clinic_id = (select private.my_active_clinic())));

-- directory_clinics: entri yang belum diklaim untuk semua; admin melihat semuanya.
grant select on public.directory_clinics to anon, authenticated;
create policy directory_clinics_read_public on public.directory_clinics for select to anon, authenticated
  using (claimed_by is null);
create policy directory_clinics_read_admin on public.directory_clinics for select to authenticated
  using ((select private.my_role()) = 'admin');

-- Pencarian ----------------------------------------------------------------------------------------------
-- security invoker: RLS dan hak kolom pemanggil tetap berlaku. Hanya klinik yang bisa dipesan yang muncul.
-- p_sort: 'name' (bawaan) atau 'rating'. p_limit dibatasi 1..50.
create function public.search_clinics(
  p_query text default null,
  p_district text default null,
  p_specialty int default null,
  p_open_today boolean default false,
  p_sort text default 'name',
  p_limit int default 20,
  p_offset int default 0)
returns table (
  id uuid, name text, kind text, address text, district text, lat double precision, lng double precision,
  phone text, opening_hours jsonb, rating_avg numeric, rating_count int, open_today boolean,
  specialties text[])
language sql stable security invoker set search_path = '' as $$
  with params as (
    select
      case when nullif(btrim(p_query), '') is null then null
           else '%' || replace(replace(replace(btrim(p_query), '\', '\\'), '%', '\%'), '_', '\_') || '%'
      end as pattern,
      extract(isodow from private.today())::int::text as dow
  ),
  hits as (
    select c.id, c.name, c.kind, c.address, c.district::text as district, c.lat, c.lng, c.phone,
           c.opening_hours, c.rating_avg, c.rating_count,
           coalesce(jsonb_array_length(
             case when jsonb_typeof(c.opening_hours -> pr.dow) = 'array' then c.opening_hours -> pr.dow end
           ), 0) > 0 as open_today,
           array(select distinct s.name from public.doctors d join public.specialties s on s.id = d.specialty_id
                 where d.clinic_id = c.id and d.status = 'approved' order by s.name) as specialties
    from public.clinics c cross join params pr
    where c.status = 'approved'
      and c.license_expires_on >= private.today()
      and (p_district is null or c.district::text = p_district)
      and (p_specialty is null or exists (
             select 1 from public.doctors d
             where d.clinic_id = c.id and d.status = 'approved' and d.specialty_id = p_specialty))
      and (pr.pattern is null
           or c.name ilike pr.pattern
           or exists (select 1 from public.doctors d join public.specialties s on s.id = d.specialty_id
                      where d.clinic_id = c.id and d.status = 'approved'
                        and (d.name ilike pr.pattern or s.name ilike pr.pattern)))
  )
  select * from hits h
  where p_open_today is not true or h.open_today
  order by case when p_sort = 'rating' then h.rating_avg end desc nulls last,
           case when p_sort = 'rating' then h.rating_count end desc nulls last,
           h.name, h.id
  limit least(greatest(coalesce(p_limit, 20), 1), 50)
  offset greatest(coalesce(p_offset, 0), 0)
$$;

revoke all on function public.search_clinics(text, text, int, boolean, text, int, int)
  from public, anon, authenticated;
grant execute on function public.search_clinics(text, text, int, boolean, text, int, int)
  to anon, authenticated;
