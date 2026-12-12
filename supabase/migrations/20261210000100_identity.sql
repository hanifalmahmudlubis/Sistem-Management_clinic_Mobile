-- Akun: profil, peran, log tindakan, dan pembantu akses di skema `private`.
--
-- Aturan dasar (berlaku untuk semua migrasi):
-- * RLS aktif di setiap tabel public, default tolak. Hak tabel bawaan Supabase untuk anon/authenticated
--   dicabut, lalu diberikan per kolom seperlunya.
-- * Fungsi `security definer` selalu `set search_path = ''`; `execute` dicabut dari public lalu diberikan
--   ke peran yang perlu saja.
-- * Waktu aturan bisnis memakai private.clock() / private.today() (WIB), bukan now().

-- Tabel dan fungsi baru buatan postgres di public tidak lagi otomatis terbuka untuk anon/authenticated;
-- setiap objek memberi hak secara eksplisit. Catatan: revoke per skema tidak bisa mencabut EXECUTE bawaan
-- global untuk PUBLIC, jadi setiap fungsi tetap wajib `revoke ... from public` sendiri (dijaga tes 02).
alter default privileges for role postgres in schema public
  revoke execute on functions from public, anon, authenticated;
alter default privileges for role postgres in schema public
  revoke all on tables from anon, authenticated;

-- Skema private tidak masuk `api.schemas`, jadi tidak bisa dipanggil lewat REST/GraphQL. anon dan
-- authenticated tetap perlu USAGE karena kebijakan RLS memanggil pembantunya atas nama mereka.
create schema private;
revoke all on schema private from public;
grant usage on schema private to anon, authenticated;

-- Waktu ---------------------------------------------------------------------------------------------------
create function private.clock() returns timestamptz
language sql stable set search_path = '' as $$ select now() $$;

create function private.today() returns date
language sql stable set search_path = '' as $$
  select (private.clock() at time zone 'Asia/Jakarta')::date
$$;

-- Sesi kuat: authenticator (aal2) DAN login pertama memakai password. Kode email + authenticator
-- tidak cukup untuk akun mitra.
create function private.is_strong() returns boolean
language sql stable set search_path = '' as $$
  select coalesce(auth.jwt() ->> 'aal', '') = 'aal2'
     and exists (
       select 1 from jsonb_array_elements(
         case when jsonb_typeof(auth.jwt() -> 'amr') = 'array' then auth.jwt() -> 'amr' else '[]'::jsonb end
       ) as e
       where (case when jsonb_typeof(e) = 'object' then e ->> 'method' else e #>> '{}' end) = 'password')
$$;

-- Profil ---------------------------------------------------------------------------------------------------
create table public.profiles (
  id uuid primary key references auth.users (id) on delete cascade,
  role text not null default 'user' check (role in ('user', 'clinic', 'doctor', 'admin')),
  full_name text check (full_name is null or char_length(full_name) between 2 and 100),
  phone text check (phone is null or phone ~ '^\+?[0-9]{8,15}$'),
  consent_at timestamptz
);
comment on column public.profiles.role is
  'Hanya diubah oleh fungsi database atau skrip SQL pemilik proyek; tidak pernah oleh pemilik akun.';

alter table public.profiles enable row level security;
revoke all on table public.profiles from anon, authenticated;
grant select on table public.profiles to authenticated;

-- Peran efektif: 'user' apa adanya; clinic/doctor/admin hanya pada sesi kuat, selain itu null.
create function private.my_role() returns text
language sql stable security definer set search_path = '' as $$
  select case when p.role = 'user' then 'user'
              when private.is_strong() then p.role
         end
  from public.profiles p
  where p.id = auth.uid()
$$;

create policy profiles_read_own on public.profiles for select to authenticated
  using (id = (select auth.uid()));
-- Admin hanya membaca profil mitra (clinic/doctor/admin), tidak pernah nama/telepon pasien (spec §5).
create policy profiles_read_admin on public.profiles for select to authenticated
  using ((select private.my_role()) = 'admin' and role in ('clinic', 'doctor', 'admin'));

-- Akun baru selalu 'user'. Metadata pendaftaran (raw_user_meta_data / raw_app_meta_data) diabaikan.
create function private.handle_new_user() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.profiles (id, role) values (new.id, 'user') on conflict (id) do nothing;
  return new;
end $$;

create trigger on_auth_user_created after insert on auth.users
  for each row execute function private.handle_new_user();

-- Melengkapi profil setelah login pertama. Persetujuan pemrosesan data kesehatan wajib.
create function public.complete_profile(p_full_name text, p_phone text, p_consent boolean)
returns public.profiles
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(regexp_replace(coalesce(p_full_name, ''), '\s+', ' ', 'g'));
  v_phone text := regexp_replace(coalesce(p_phone, ''), '[\s\-().]', '', 'g');
  v_row public.profiles;
begin
  if auth.uid() is null then
    raise exception using errcode = 'P0001', message = 'forbidden';
  end if;
  if p_consent is not true then
    raise exception using errcode = 'P0001', message = 'consent_required';
  end if;
  if char_length(v_name) not between 2 and 100 then
    raise exception using errcode = 'P0001', message = 'invalid_name';
  end if;
  if v_phone !~ '^\+?[0-9]{8,15}$' then
    raise exception using errcode = 'P0001', message = 'invalid_phone';
  end if;

  update public.profiles
     set full_name = v_name, phone = v_phone, consent_at = private.clock()
   where id = auth.uid()
  returning * into v_row;
  if not found then
    raise exception using errcode = 'P0001', message = 'forbidden';
  end if;
  return v_row;
end $$;

-- Log tindakan (append-only) ---------------------------------------------------------------------------
create table public.audit_logs (
  id bigint generated always as identity primary key,
  actor_id uuid,  -- sengaja tanpa FK: log tetap utuh walau akun dihapus
  action text not null,
  target text,
  target_id uuid,
  reason text,
  created_at timestamptz not null default now()
);
create index audit_logs_target_idx on public.audit_logs (target, target_id);

alter table public.audit_logs enable row level security;
revoke all on table public.audit_logs from anon, authenticated;
revoke all on sequence public.audit_logs_id_seq from anon, authenticated;
grant select on table public.audit_logs to authenticated;
create policy audit_logs_read_admin on public.audit_logs for select to authenticated
  using ((select private.my_role()) = 'admin');

create function private.audit_logs_immutable() returns trigger
language plpgsql set search_path = '' as $$
begin
  raise exception using errcode = 'P0001', message = 'forbidden';
end $$;

create trigger audit_logs_no_update before update or delete on public.audit_logs
  for each row execute function private.audit_logs_immutable();
create trigger audit_logs_no_truncate before truncate on public.audit_logs
  for each statement execute function private.audit_logs_immutable();

-- Hanya dipanggil fungsi security definer lain (pemiliknya sama), tidak diberikan ke peran API.
create function private.log(action text, target text, target_id uuid, reason text) returns void
language sql security definer set search_path = '' as $$
  insert into public.audit_logs (actor_id, action, target, target_id, reason, created_at)
  values (auth.uid(), action, target, target_id, reason, private.clock())
$$;

-- Hak eksekusi --------------------------------------------------------------------------------------------
revoke all on function private.clock(), private.today(), private.is_strong(), private.my_role(),
  private.handle_new_user(), private.audit_logs_immutable(), private.log(text, text, uuid, text)
  from public, anon, authenticated;
grant execute on function private.clock(), private.today(), private.is_strong(), private.my_role()
  to anon, authenticated;

revoke all on function public.complete_profile(text, text, boolean) from public, anon, authenticated;
grant execute on function public.complete_profile(text, text, boolean) to authenticated;
