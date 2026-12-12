-- Verifikasi klinik dan dokter: draf pendaftaran, pengajuan, keputusan admin, usulan perubahan, dokter, dan
-- undangan dokter.
--
-- Alur status klinik (spec §7):
--   draft -> submitted -> approved <-> suspended
--   submitted -> needs_revision -> submitted
--   submitted -> rejected (akhir)
-- Transisi lain gagal `invalid_transition`.
--
-- Peran: pemohon klinik tetap `user` sampai admin menyetujui (peran tidak pernah dipilih sendiri). Selama itu
-- ia membaca kliniknya lewat private.my_application() (pemilik + sesi kuat). Persetujuan mengubah perannya
-- menjadi `clinic`. Dokter mendapat peran `doctor` saat menerima undangan dengan email yang sama.
--
-- Semua perubahan status lewat fungsi di bawah; tidak ada hak tulis langsung ke kolom status/izin.

-- Sequence baru buatan postgres di public tidak otomatis terbuka untuk peran API.
alter default privileges for role postgres in schema public
  revoke all on sequences from anon, authenticated;

-- Klinik: draf boleh belum lengkap ------------------------------------------------------------------------
alter table public.clinics
  alter column name drop not null,
  alter column kind drop not null,
  alter column address drop not null,
  alter column district drop not null,
  add column directory_id uuid references public.directory_clinics (id) on delete set null,
  add constraint clinics_complete_unless_draft check (
    status = 'draft' or (name is not null and kind is not null and address is not null and district is not null));

-- Dokter: kapan terakhir lolos pemeriksaan admin (tidak dibuka ke API). Dipakai saat diaktifkan kembali.
alter table public.doctors add column verified_at timestamptz;
update public.doctors set verified_at = now() where status = 'approved';

-- Tabel baru ----------------------------------------------------------------------------------------------
create table public.clinic_changes (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  payload jsonb not null check (jsonb_typeof(payload) = 'object'),
  status text not null default 'pending' check (status in ('pending', 'approved', 'rejected')),
  reason text,
  created_at timestamptz not null default now(),
  decided_at timestamptz,
  decided_by uuid
);
create unique index clinic_changes_one_pending on public.clinic_changes (clinic_id) where status = 'pending';

-- Catatan pemeriksaan admin saat menyetujui klinik. Empat centang wajib true dan sumber nomor telepon diisi.
create table public.clinic_checks (
  clinic_id uuid primary key references public.clinics (id) on delete cascade,
  license_ok boolean not null,
  nib_ok boolean not null,
  sip_ok boolean not null,
  phone_ok boolean not null,
  phone_source text not null,
  admin_id uuid not null,
  checked_at timestamptz not null default now()
);

-- Kode undangan hanya disimpan sebagai hash sha256; kodenya sendiri hanya dikembalikan sekali ke klinik.
create table public.doctor_invites (
  id uuid primary key default gen_random_uuid(),
  doctor_id uuid not null references public.doctors (id) on delete cascade,
  email text not null,
  code_hash text not null unique,
  expires_at timestamptz not null,
  used_at timestamptz,
  created_at timestamptz not null default now()
);
create index doctor_invites_doctor_idx on public.doctor_invites (doctor_id);

-- Percobaan kode undangan yang salah, untuk batas 5 per jam per akun.
create table public.invite_attempts (
  id bigint generated always as identity primary key,
  user_id uuid not null references auth.users (id) on delete cascade,
  attempted_at timestamptz not null default now()
);
create index invite_attempts_user_idx on public.invite_attempts (user_id, attempted_at);

alter table public.clinic_changes enable row level security;
alter table public.clinic_checks enable row level security;
alter table public.doctor_invites enable row level security;
alter table public.invite_attempts enable row level security;
revoke all on table public.clinic_changes, public.clinic_checks, public.doctor_invites, public.invite_attempts
  from anon, authenticated;
revoke all on sequence public.invite_attempts_id_seq from anon, authenticated;

-- Pembantu ------------------------------------------------------------------------------------------------
create function private.fail(p_code text) returns void
language plpgsql set search_path = '' as $$
begin
  raise exception using errcode = 'P0001', message = p_code;
end $$;

-- Klinik milik pemanggil pada sesi kuat, apa pun statusnya (pemohon `user` atau akun `clinic`).
create function private.my_application() returns uuid
language sql stable security definer set search_path = '' as $$
  select c.id from public.clinics c where c.owner_id = auth.uid() and private.is_strong()
$$;

create function private.require_admin() returns void
language plpgsql stable set search_path = '' as $$
begin
  if private.my_role() is distinct from 'admin' then
    perform private.fail('forbidden');
  end if;
end $$;

-- Teks bersih: spasi dirapikan, kosong menjadi null.
create function private.clean(p text) returns text
language sql immutable set search_path = '' as $$
  select nullif(btrim(regexp_replace(coalesce(p, ''), '\s+', ' ', 'g')), '')
$$;

-- Kunci pembanding nomor izin/NIB/SIP: tanpa spasi, huruf kecil.
create function private.norm_key(p text) returns text
language sql immutable set search_path = '' as $$
  select nullif(lower(regexp_replace(coalesce(p, ''), '\s+', '', 'g')), '')
$$;

-- Digit nomor telepon untuk pembanding; awalan 62 dianggap 0. Kosong menjadi null.
create function private.phone_digits(p text) returns text
language sql immutable set search_path = '' as $$
  select nullif(regexp_replace(regexp_replace(coalesce(p, ''), '\D', '', 'g'), '^62', '0'), '')
$$;

create function private.parse_date(p text) returns date
language plpgsql immutable set search_path = '' as $$
begin
  if p !~ '^\d{4}-\d{2}-\d{2}$' then
    perform private.fail('invalid_date');
  end if;
  return p::date;
exception when datetime_field_overflow or invalid_datetime_format then
  perform private.fail('invalid_date');
end $$;

-- Nomor izin dan NIB tidak boleh dipakai klinik lain yang submitted/approved/suspended. Kunci advisory
-- menyerialkan pemeriksaan ini agar dua pengajuan serentak tidak lolos bersamaan.
create function private.assert_license_free(p_clinic uuid, p_license text, p_nib text) returns void
language plpgsql set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('klinikku.clinic_license'));
  if exists (select 1 from public.clinic_licenses l join public.clinics c on c.id = l.clinic_id
             where c.id <> p_clinic and c.status in ('submitted', 'approved', 'suspended')
               and private.norm_key(l.license_no) = private.norm_key(p_license)) then
    perform private.fail('license_in_use');
  end if;
  if exists (select 1 from public.clinic_licenses l join public.clinics c on c.id = l.clinic_id
             where c.id <> p_clinic and c.status in ('submitted', 'approved', 'suspended')
               and private.norm_key(l.nib) = private.norm_key(p_nib)) then
    perform private.fail('nib_in_use');
  end if;
end $$;

-- Memeriksa dan merapikan isian klinik. Hanya kunci di p_allowed yang diterima; p_strict = tidak boleh kosong.
-- Hasil: jsonb berisi nilai yang sudah dirapikan (string/number/boolean/null).
create function private.clinic_fields(p jsonb, p_allowed text[], p_strict boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  k text;
  v text;
  t text;
  n double precision;
  out jsonb := '{}';
  err text;
begin
  if p is null or jsonb_typeof(p) <> 'object' or p = '{}'::jsonb then
    perform private.fail('invalid_payload');
  end if;
  for k in select jsonb_object_keys(p) loop
    if not (k = any (p_allowed)) then
      perform private.fail('invalid_payload');
    end if;
    t := jsonb_typeof(p -> k);
    err := case k
      when 'name' then 'invalid_clinic_name' when 'kind' then 'invalid_kind' when 'address' then 'invalid_address'
      when 'district' then 'invalid_district' when 'phone' then 'invalid_phone' when 'contact_phone' then 'invalid_phone'
      when 'nib' then 'invalid_nib' when 'license_no' then 'invalid_license' when 'pj_name' then 'invalid_pj_name'
      when 'pj_sip' then 'invalid_sip' when 'contact_name' then 'invalid_contact_name'
      when 'lat' then 'invalid_location' when 'lng' then 'invalid_location'
      when 'license_expires_on' then 'invalid_date' when 'pj_sip_expires_on' then 'invalid_date'
      else 'invalid_payload' end;

    if k = 'declared' then
      if t <> 'boolean' then perform private.fail('invalid_payload'); end if;
      out := out || jsonb_build_object(k, p -> k);
      continue;
    end if;

    if k in ('lat', 'lng') then
      if t = 'null' and not p_strict then
        out := out || jsonb_build_object(k, null);
        continue;
      end if;
      if t <> 'number' then perform private.fail(err); end if;
      n := (p ->> k)::double precision;
      if (k = 'lat' and n not between -90 and 90) or (k = 'lng' and n not between -180 and 180) then
        perform private.fail(err);
      end if;
      out := out || jsonb_build_object(k, n);
      continue;
    end if;

    if t not in ('string', 'null') then perform private.fail(err); end if;
    v := private.clean(p ->> k);
    if k in ('phone', 'contact_phone') then v := nullif(regexp_replace(coalesce(v, ''), '[\s\-().]', '', 'g'), ''); end if;
    if k = 'nib' then v := nullif(regexp_replace(coalesce(v, ''), '\s', '', 'g'), ''); end if;

    if v is null then
      -- Data identitas klinik tidak pernah dikosongkan; isian lain boleh kosong selama masih draf.
      if p_strict or k in ('name', 'kind', 'address', 'district') then perform private.fail(err); end if;
      out := out || jsonb_build_object(k, null);
      continue;
    end if;

    if (k = 'name' and char_length(v) not between 3 and 120)
       or (k = 'kind' and v not in ('pratama', 'utama'))
       or (k = 'address' and char_length(v) not between 5 and 300)
       or (k = 'phone' and v !~ '^\+?[0-9]{6,15}$')
       or (k = 'contact_phone' and v !~ '^\+?[0-9]{8,15}$')
       or (k = 'nib' and v !~ '^[0-9]{13}$')
       or (k in ('license_no', 'pj_sip') and char_length(v) not between 3 and 60)
       or (k = 'pj_name' and char_length(v) not between 3 and 120)
       or (k = 'contact_name' and char_length(v) not between 2 and 100) then
      perform private.fail(err);
    end if;
    if k = 'district' then
      begin
        perform v::public.medan_district;
      exception when check_violation then
        perform private.fail(err);
      end;
    end if;
    if k in ('license_expires_on', 'pj_sip_expires_on') then
      v := private.parse_date(v)::text;
    end if;
    out := out || jsonb_build_object(k, v);
  end loop;
  return out;
end $$;

-- Menulis isian yang sudah dirapikan (hasil clinic_fields) ke clinics dan clinic_licenses.
create function private.write_clinic_fields(p_clinic uuid, n jsonb) returns void
language plpgsql set search_path = '' as $$
begin
  update public.clinics set
    name = case when n ? 'name' then n ->> 'name' else name end,
    kind = case when n ? 'kind' then n ->> 'kind' else kind end,
    address = case when n ? 'address' then n ->> 'address' else address end,
    district = case when n ? 'district' then (n ->> 'district')::public.medan_district else district end,
    phone = case when n ? 'phone' then n ->> 'phone' else phone end,
    lat = case when n ? 'lat' then (n ->> 'lat')::double precision else lat end,
    lng = case when n ? 'lng' then (n ->> 'lng')::double precision else lng end,
    license_expires_on = case when n ? 'license_expires_on' then (n ->> 'license_expires_on')::date
                              else license_expires_on end
  where id = p_clinic;

  update public.clinic_licenses set
    license_no = case when n ? 'license_no' then n ->> 'license_no' else license_no end,
    nib = case when n ? 'nib' then n ->> 'nib' else nib end,
    pj_name = case when n ? 'pj_name' then n ->> 'pj_name' else pj_name end,
    pj_sip = case when n ? 'pj_sip' then n ->> 'pj_sip' else pj_sip end,
    pj_sip_expires_on = case when n ? 'pj_sip_expires_on' then (n ->> 'pj_sip_expires_on')::date
                             else pj_sip_expires_on end,
    contact_name = case when n ? 'contact_name' then n ->> 'contact_name' else contact_name end,
    contact_phone = case when n ? 'contact_phone' then n ->> 'contact_phone' else contact_phone end,
    declared_at = case when n ? 'declared' then case when (n ->> 'declared')::boolean then private.clock() end
                       else declared_at end
  where clinic_id = p_clinic;
end $$;

-- Memeriksa dan merapikan isian dokter. p_new = semua kolom wajib harus ada.
create function private.doctor_fields(p jsonb, p_new boolean) returns jsonb
language plpgsql stable set search_path = '' as $$
declare
  k text;
  t text;
  v text;
  i bigint;
  out jsonb := '{}';
begin
  if p is null or jsonb_typeof(p) <> 'object' or p = '{}'::jsonb then
    perform private.fail('invalid_payload');
  end if;
  for k in select jsonb_object_keys(p) loop
    t := jsonb_typeof(p -> k);
    case k
      when 'specialty_id', 'fee', 'slot_minutes' then
        if t <> 'number' or (p ->> k) !~ '^[0-9]+$' then
          perform private.fail(case k when 'specialty_id' then 'invalid_specialty' when 'fee' then 'invalid_fee'
                                      else 'invalid_duration' end);
        end if;
        i := (p ->> k)::bigint;
        if k = 'specialty_id' and not exists (select 1 from public.specialties s where s.id = i) then
          perform private.fail('invalid_specialty');
        elsif k = 'fee' and i > 100000000 then
          perform private.fail('invalid_fee');
        elsif k = 'slot_minutes' and i not between 5 and 120 then
          perform private.fail('invalid_duration');
        end if;
        out := out || jsonb_build_object(k, i);
      when 'name', 'bio', 'email', 'sip', 'sip_expires_on' then
        if t not in ('string', 'null') then perform private.fail('invalid_payload'); end if;
        v := case when k = 'bio' then nullif(btrim(p ->> k), '') else private.clean(p ->> k) end;
        if k = 'name' and (v is null or char_length(v) not between 3 and 120) then
          perform private.fail('invalid_doctor_name');
        elsif k = 'bio' and char_length(coalesce(v, '')) > 2000 then
          perform private.fail('invalid_bio');
        elsif k = 'email' then
          v := lower(coalesce(v, ''));
          if v !~ '^[^@\s]+@[^@\s]+\.[^@\s]{2,}$' or char_length(v) > 254 then perform private.fail('invalid_email'); end if;
        elsif k = 'sip' and (v is null or char_length(v) not between 3 and 60) then
          perform private.fail('invalid_sip');
        elsif k = 'sip_expires_on' then
          if v is null then perform private.fail('invalid_date'); end if;
          if private.parse_date(v) < private.today() then perform private.fail('sip_expired'); end if;
        end if;
        out := out || jsonb_build_object(k, v);
      else
        perform private.fail('invalid_payload');
    end case;
  end loop;
  if p_new then
    if not out ? 'name' then perform private.fail('invalid_doctor_name'); end if;
    if not out ? 'specialty_id' then perform private.fail('invalid_specialty'); end if;
    if not out ? 'email' then perform private.fail('invalid_email'); end if;
    if not out ? 'sip' then perform private.fail('invalid_sip'); end if;
    if not out ? 'sip_expires_on' then perform private.fail('invalid_date'); end if;
  end if;
  return out;
end $$;

-- 8 karakter dari alfabet tanpa huruf/angka yang mirip (I, L, O, 0, 1). Sampel ditolak bila >= 248 agar
-- setiap karakter sama peluangnya (248 = 31 * 8).
create function private.invite_code() returns text
language plpgsql volatile set search_path = '' as $$
declare
  alphabet constant text := 'ABCDEFGHJKMNPQRSTUVWXYZ23456789';
  code text := '';
  bytes bytea;
  b int;
begin
  while char_length(code) < 8 loop
    bytes := extensions.gen_random_bytes(16);
    for j in 0..15 loop
      b := get_byte(bytes, j);
      if b < 248 then
        code := code || substr(alphabet, (b % 31) + 1, 1);
        exit when char_length(code) = 8;
      end if;
    end loop;
  end loop;
  return code;
end $$;

create function private.invite_hash(p_code text) returns text
language sql immutable set search_path = '' as $$
  select encode(extensions.digest(upper(regexp_replace(coalesce(p_code, ''), '[\s\-]', '', 'g')), 'sha256'), 'hex')
$$;

revoke all on function private.fail(text), private.my_application(), private.require_admin(), private.clean(text),
  private.norm_key(text), private.phone_digits(text), private.parse_date(text), private.assert_license_free(uuid, text, text),
  private.clinic_fields(jsonb, text[], boolean), private.write_clinic_fields(uuid, jsonb),
  private.doctor_fields(jsonb, boolean), private.invite_code(), private.invite_hash(text)
  from public, anon, authenticated;
-- Dipakai kebijakan RLS atas nama peran API.
grant execute on function private.my_application() to authenticated;

-- RLS dan hak kolom ---------------------------------------------------------------------------------------
-- Pemohon (masih `user`) membaca klinik dan data izinnya sendiri pada sesi kuat.
create policy clinics_read_applicant on public.clinics for select to authenticated
  using (id = (select private.my_application()));

-- Admin hanya membaca klinik yang sudah diajukan (draf belum dikirim tetap milik pemohon).
drop policy clinics_read_admin on public.clinics;
create policy clinics_read_admin on public.clinics for select to authenticated
  using ((select private.my_role()) = 'admin' and status <> 'draft');

drop policy clinic_licenses_read on public.clinic_licenses;
create policy clinic_licenses_read on public.clinic_licenses for select to authenticated
  using (clinic_id = (select private.my_application())
         or ((select private.my_role()) = 'admin'
             and exists (select 1 from public.clinics c where c.id = clinic_id and c.status <> 'draft')));

-- Telepon kantor diperiksa admin lewat sumber lain, dan titik koordinat menentukan lokasi di peta: setelah
-- disetujui keduanya hanya berubah lewat usulan perubahan. Deskripsi dan jam buka tetap bebas.
revoke update (phone, lat, lng) on public.clinics from authenticated;

grant select (id, clinic_id, payload, status, reason, created_at, decided_at) on public.clinic_changes to authenticated;
create policy clinic_changes_read on public.clinic_changes for select to authenticated
  using (clinic_id = (select private.my_clinic()) or (select private.my_role()) = 'admin');

grant select on public.clinic_checks to authenticated;
create policy clinic_checks_read_admin on public.clinic_checks for select to authenticated
  using ((select private.my_role()) = 'admin');

-- doctor_invites dan invite_attempts: tanpa hak API sama sekali.

-- Fungsi pemohon / klinik ---------------------------------------------------------------------------------

-- Id klinik pemanggil (draf atau sudah berjalan) pada sesi kuat; null bila belum ada. security invoker.
create function public.my_clinic_id() returns uuid
language sql stable security invoker set search_path = '' as $$
  select private.my_application()
$$;

-- Memulai draf. Hanya sesi kuat, akun `user` yang belum pernah membuat profil pasien dan bukan dokter.
-- Memanggil ulang mengembalikan klinik yang sudah ada (satu akun satu klinik).
create function public.start_clinic(p_directory_id uuid) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_dir public.directory_clinics;
  v_id uuid;
begin
  if v_uid is null or not private.is_strong() then
    perform private.fail('forbidden');
  end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  select c.id into v_id from public.clinics c where c.owner_id = v_uid;
  if v_id is not null then
    return v_id;
  end if;
  if v_prof.id is null or v_prof.role <> 'user' or v_prof.consent_at is not null
     or exists (select 1 from public.doctors d where d.user_id = v_uid) then
    perform private.fail('account_in_use');
  end if;
  if p_directory_id is not null then
    select * into v_dir from public.directory_clinics where id = p_directory_id and claimed_by is null;
    if v_dir.id is null then
      perform private.fail('not_found');
    end if;
  end if;
  insert into public.clinics (owner_id, name, district, lat, lng, directory_id, status)
  values (v_uid,
          case when char_length(private.clean(v_dir.name)) between 3 and 120 then private.clean(v_dir.name) end,
          v_dir.district, v_dir.lat, v_dir.lng, v_dir.id, 'draft')
  returning id into v_id;
  insert into public.clinic_licenses (clinic_id) values (v_id);
  return v_id;
end $$;

-- Menyimpan sebagian isian draf (dipanggil di setiap langkah formulir). Hanya status draft/needs_revision.
create function public.save_clinic_draft(p jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic public.clinics;
begin
  select * into v_clinic from public.clinics where id = private.my_application() for update;
  if v_clinic.id is null then
    perform private.fail('forbidden');
  end if;
  if v_clinic.status not in ('draft', 'needs_revision') then
    perform private.fail('invalid_transition');
  end if;
  perform private.write_clinic_fields(v_clinic.id, private.clinic_fields(p, array[
    'name', 'kind', 'address', 'district', 'lat', 'lng', 'phone', 'license_no', 'license_expires_on', 'nib',
    'pj_name', 'pj_sip', 'pj_sip_expires_on', 'contact_name', 'contact_phone', 'declared'], false));
end $$;

create function public.submit_clinic() returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.clinics;
  l public.clinic_licenses;
begin
  select * into c from public.clinics where id = private.my_application() for update;
  if c.id is null then
    perform private.fail('forbidden');
  end if;
  if c.status not in ('draft', 'needs_revision') then
    perform private.fail('invalid_transition');
  end if;
  select * into l from public.clinic_licenses where clinic_id = c.id;
  if c.name is null or c.kind is null or c.address is null or c.district is null or c.phone is null
     or c.license_expires_on is null or l.license_no is null or l.pj_name is null or l.pj_sip is null
     or l.pj_sip_expires_on is null or l.contact_name is null or l.contact_phone is null then
    perform private.fail('incomplete');
  end if;
  if l.nib is null or l.nib !~ '^[0-9]{13}$' then
    perform private.fail('invalid_nib');
  end if;
  if c.license_expires_on < private.today() then
    perform private.fail('license_expired');
  end if;
  if l.pj_sip_expires_on < private.today() then
    perform private.fail('sip_expired');
  end if;
  if l.declared_at is null then
    perform private.fail('declaration_required');
  end if;
  perform private.assert_license_free(c.id, l.license_no, l.nib);
  update public.clinics set status = 'submitted', status_reason = null where id = c.id;
  perform private.log('clinic_submitted', 'clinic', c.id, null);
end $$;

-- Usulan perubahan data terverifikasi (nama, alamat, telepon kantor, koordinat, izin, penanggung jawab) untuk
-- klinik approved. Data lama tetap tampil sampai admin menyetujui.
create function public.request_clinic_change(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.my_active_clinic();
  v_payload jsonb;
  v_id uuid;
begin
  if v_clinic is null then
    perform private.fail('forbidden');
  end if;
  v_payload := private.clinic_fields(p, array[
    'name', 'kind', 'address', 'district', 'phone', 'lat', 'lng', 'license_no', 'license_expires_on', 'nib',
    'pj_name', 'pj_sip', 'pj_sip_expires_on', 'contact_name', 'contact_phone'], true);
  if (v_payload ->> 'license_expires_on')::date < private.today() then
    perform private.fail('license_expired');
  end if;
  if (v_payload ->> 'pj_sip_expires_on')::date < private.today() then
    perform private.fail('sip_expired');
  end if;
  if exists (select 1 from public.clinic_changes where clinic_id = v_clinic and status = 'pending') then
    perform private.fail('change_pending');
  end if;
  insert into public.clinic_changes (clinic_id, payload, created_at)
  values (v_clinic, v_payload, private.clock())
  returning id into v_id;
  return v_id;
exception when unique_violation then
  perform private.fail('change_pending');
end $$;

create function public.add_doctor(p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.my_active_clinic();
  n jsonb;
  v_id uuid;
begin
  if v_clinic is null then
    perform private.fail('forbidden');
  end if;
  n := private.doctor_fields(p, true);
  insert into public.doctors (clinic_id, name, specialty_id, fee, slot_minutes, bio, status)
  values (v_clinic, n ->> 'name', (n ->> 'specialty_id')::int, coalesce((n ->> 'fee')::int, 0),
          coalesce((n ->> 'slot_minutes')::int, 15), n ->> 'bio', 'pending')
  returning id into v_id;
  insert into public.doctor_licenses (doctor_id, email, sip, sip_expires_on)
  values (v_id, n ->> 'email', n ->> 'sip', (n ->> 'sip_expires_on')::date);
  return v_id;
end $$;

-- Mengubah nama atau SIP dokter yang sudah diperiksa mengembalikannya ke `pending`; tarif, bio, durasi,
-- dan spesialisasi tidak.
create function public.update_doctor(p_doctor uuid, p jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.doctors;
  l public.doctor_licenses;
  n jsonb;
  v_recheck boolean;
begin
  select * into d from public.doctors
  where id = p_doctor and clinic_id = private.my_active_clinic() for update;
  if d.id is null then
    perform private.fail('forbidden');
  end if;
  select * into l from public.doctor_licenses where doctor_id = d.id for update;
  n := private.doctor_fields(p, false);
  if n ? 'email' and d.user_id is not null and n ->> 'email' is distinct from l.email then
    perform private.fail('doctor_linked');
  end if;
  v_recheck := (n ? 'name' and n ->> 'name' is distinct from d.name)
            or (n ? 'sip' and private.norm_key(n ->> 'sip') is distinct from private.norm_key(l.sip))
            or (n ? 'sip_expires_on' and (n ->> 'sip_expires_on')::date is distinct from l.sip_expires_on);

  update public.doctors set
    name = coalesce(n ->> 'name', name),
    specialty_id = coalesce((n ->> 'specialty_id')::int, specialty_id),
    fee = coalesce((n ->> 'fee')::int, fee),
    slot_minutes = coalesce((n ->> 'slot_minutes')::int, slot_minutes),
    bio = case when n ? 'bio' then n ->> 'bio' else bio end,
    status = case when v_recheck and status in ('approved', 'rejected') then 'pending' else status end,
    status_reason = case when v_recheck and status in ('approved', 'rejected') then null else status_reason end,
    verified_at = case when v_recheck then null else verified_at end
  where id = d.id;

  update public.doctor_licenses set
    email = coalesce(n ->> 'email', email),
    sip = coalesce(n ->> 'sip', sip),
    sip_expires_on = coalesce((n ->> 'sip_expires_on')::date, sip_expires_on)
  where doctor_id = d.id;

  -- Undangan terikat pada email lama.
  if n ? 'email' and n ->> 'email' is distinct from l.email then
    delete from public.doctor_invites where doctor_id = d.id and used_at is null;
  end if;
end $$;

-- Nonaktif: dokter disembunyikan. Aktif kembali: approved bila sudah pernah lolos pemeriksaan, selain itu pending.
create function public.set_doctor_active(p_doctor uuid, p_active boolean) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.doctors;
begin
  select * into d from public.doctors
  where id = p_doctor and clinic_id = private.my_active_clinic() for update;
  if d.id is null then
    perform private.fail('forbidden');
  end if;
  if p_active is true and d.status = 'inactive' then
    update public.doctors set status = case when verified_at is not null then 'approved' else 'pending' end
    where id = d.id;
  elsif p_active is false and d.status in ('approved', 'pending') then
    update public.doctors set status = 'inactive' where id = d.id;
  else
    perform private.fail('invalid_transition');
  end if;
end $$;

-- Membuat kode undangan baru (menggantikan yang belum dipakai). Kode dikembalikan sekali dan hanya hash-nya
-- yang disimpan.
create function public.create_doctor_invite(p_doctor uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare
  d public.doctors;
  v_email text;
  v_code text;
begin
  select * into d from public.doctors
  where id = p_doctor and clinic_id = private.my_active_clinic() for update;
  if d.id is null then
    perform private.fail('forbidden');
  end if;
  if d.user_id is not null then
    perform private.fail('doctor_linked');
  end if;
  if d.status not in ('pending', 'approved') then
    perform private.fail('invalid_transition');
  end if;
  select l.email into v_email from public.doctor_licenses l where l.doctor_id = d.id;
  if v_email is null then
    perform private.fail('invalid_email');
  end if;
  delete from public.doctor_invites where doctor_id = d.id and used_at is null;
  loop
    v_code := private.invite_code();
    exit when not exists (select 1 from public.doctor_invites where code_hash = private.invite_hash(v_code));
  end loop;
  insert into public.doctor_invites (doctor_id, email, code_hash, expires_at, created_at)
  values (d.id, v_email, private.invite_hash(v_code), private.clock() + interval '7 days', private.clock());
  return v_code;
end $$;

-- Dokter menerima undangan. Mengembalikan 'accepted', atau 'invite_invalid' untuk kode salah, kedaluwarsa,
-- sudah dipakai, atau email berbeda. Sengaja tidak memakai raise untuk kasus ini: percobaan salah harus tetap
-- tercatat (raise membatalkan transaksi), agar batas 5 percobaan salah per jam per akun berlaku.
create function public.accept_doctor_invite(p_code text) returns text
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_prof public.profiles;
  v_email text;
  v_invite public.doctor_invites;
begin
  if v_uid is null or not private.is_strong() then
    perform private.fail('forbidden');
  end if;
  select * into v_prof from public.profiles where id = v_uid for update;
  if v_prof.id is null or v_prof.role <> 'user' or v_prof.consent_at is not null
     or exists (select 1 from public.clinics c where c.owner_id = v_uid)
     or exists (select 1 from public.doctors d where d.user_id = v_uid) then
    perform private.fail('account_in_use');
  end if;
  if (select count(*) from public.invite_attempts a
      where a.user_id = v_uid and a.attempted_at > private.clock() - interval '1 hour') >= 5 then
    perform private.fail('too_many_attempts');
  end if;

  select u.email into v_email from auth.users u where u.id = v_uid and u.email_confirmed_at is not null;
  select i.* into v_invite
  from public.doctor_invites i join public.doctors d on d.id = i.doctor_id
  where i.code_hash = private.invite_hash(p_code)
    and i.used_at is null
    and i.expires_at > private.clock()
    and v_email is not null and lower(i.email) = lower(v_email)
    and d.user_id is null and d.status in ('pending', 'approved')
  for update of i, d;
  if v_invite.id is null then
    insert into public.invite_attempts (user_id, attempted_at) values (v_uid, private.clock());
    return 'invite_invalid';
  end if;

  update public.doctor_invites set used_at = private.clock() where id = v_invite.id;
  update public.doctors set user_id = v_uid where id = v_invite.doctor_id;
  update public.profiles set role = 'doctor' where id = v_uid;
  perform private.log('doctor_linked', 'doctor', v_invite.doctor_id, null);
  return 'accepted';
end $$;

-- Fungsi admin (setiap pemanggilan menulis tepat satu baris audit_logs) ----------------------------------

-- p_decision: approved | needs_revision | rejected. Persetujuan butuh empat centang true + sumber telepon.
create function public.decide_clinic(p_clinic uuid, p_decision text, p_reason text, p_checks jsonb) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.clinics;
  l public.clinic_licenses;
  v_reason text := private.clean(p_reason);
  v_source text;
  v_digits text;
begin
  perform private.require_admin();
  if p_decision is null or p_decision not in ('approved', 'needs_revision', 'rejected') then
    perform private.fail('invalid_decision');
  end if;
  select * into c from public.clinics where id = p_clinic for update;
  if c.id is null then
    perform private.fail('not_found');
  end if;
  if c.status <> 'submitted' then
    perform private.fail('invalid_transition');
  end if;
  select * into l from public.clinic_licenses where clinic_id = c.id;

  if p_decision = 'approved' then
    -- Sumber nomor telepon: teks minimal 8 karakter yang tidak memuat nomor dari formulir (kantor atau HP kontak),
    -- karena admin wajib menelepon lewat nomor dari sumber lain.
    if jsonb_typeof(p_checks) = 'object' and jsonb_typeof(p_checks -> 'phone_source') = 'string' then
      v_source := private.clean(p_checks ->> 'phone_source');
      v_digits := private.phone_digits(v_source);
    end if;
    if p_checks is null or jsonb_typeof(p_checks) <> 'object'
       or p_checks -> 'license_ok' is distinct from 'true'::jsonb
       or p_checks -> 'nib_ok' is distinct from 'true'::jsonb
       or p_checks -> 'sip_ok' is distinct from 'true'::jsonb
       or p_checks -> 'phone_ok' is distinct from 'true'::jsonb
       or v_source is null or char_length(v_source) < 8
       or coalesce(position(private.phone_digits(c.phone) in v_digits) > 0, false)
       or coalesce(position(private.phone_digits(l.contact_phone) in v_digits) > 0, false) then
      perform private.fail('checks_incomplete');
    end if;
    if c.license_expires_on is null or c.license_expires_on < private.today() then
      perform private.fail('license_expired');
    end if;
    if l.pj_sip_expires_on is null or l.pj_sip_expires_on < private.today() then
      perform private.fail('sip_expired');
    end if;
    -- Satu akun satu peran: pemilik tidak boleh punya profil pasien atau peran lain.
    if exists (select 1 from public.profiles p
               where p.id = c.owner_id and (p.role not in ('user', 'clinic') or p.consent_at is not null)) then
      perform private.fail('account_in_use');
    end if;
    perform private.assert_license_free(c.id, l.license_no, l.nib);
    insert into public.clinic_checks (clinic_id, license_ok, nib_ok, sip_ok, phone_ok, phone_source, admin_id, checked_at)
    values (c.id, true, true, true, true, v_source, auth.uid(), private.clock())
    on conflict (clinic_id) do update set license_ok = true, nib_ok = true, sip_ok = true, phone_ok = true,
      phone_source = excluded.phone_source, admin_id = excluded.admin_id, checked_at = excluded.checked_at;
    update public.clinics set status = 'approved', status_reason = null where id = c.id;
    update public.profiles set role = 'clinic' where id = c.owner_id;
    update public.directory_clinics set claimed_by = c.id where id = c.directory_id and claimed_by is null;
  else
    if v_reason is null then
      perform private.fail('reason_required');
    end if;
    update public.clinics set status = p_decision, status_reason = v_reason where id = c.id;
  end if;
  perform private.log('clinic_' || p_decision, 'clinic', c.id, v_reason);
end $$;

create function public.decide_clinic_change(p_change uuid, p_approve boolean, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  ch public.clinic_changes;
  l public.clinic_licenses;
  v_reason text := private.clean(p_reason);
begin
  perform private.require_admin();
  select * into ch from public.clinic_changes where id = p_change for update;
  if ch.id is null then
    perform private.fail('not_found');
  end if;
  if ch.status <> 'pending' or p_approve is null then
    perform private.fail('invalid_transition');
  end if;
  if p_approve then
    select * into l from public.clinic_licenses where clinic_id = ch.clinic_id;
    if coalesce((ch.payload ->> 'license_expires_on')::date,
                (select c.license_expires_on from public.clinics c where c.id = ch.clinic_id)) < private.today() then
      perform private.fail('license_expired');
    end if;
    if coalesce((ch.payload ->> 'pj_sip_expires_on')::date, l.pj_sip_expires_on) < private.today() then
      perform private.fail('sip_expired');
    end if;
    if ch.payload ? 'license_no' or ch.payload ? 'nib' then
      perform private.assert_license_free(ch.clinic_id, coalesce(ch.payload ->> 'license_no', l.license_no),
                                          coalesce(ch.payload ->> 'nib', l.nib));
    end if;
    perform private.write_clinic_fields(ch.clinic_id, ch.payload);
  elsif v_reason is null then
    perform private.fail('reason_required');
  end if;
  update public.clinic_changes
     set status = case when p_approve then 'approved' else 'rejected' end, reason = v_reason,
         decided_at = private.clock(), decided_by = auth.uid()
   where id = ch.id;
  perform private.log(case when p_approve then 'clinic_change_approved' else 'clinic_change_rejected' end,
                      'clinic_change', ch.id, v_reason);
end $$;

create function public.decide_doctor(p_doctor uuid, p_approve boolean, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  d public.doctors;
  v_reason text := private.clean(p_reason);
begin
  perform private.require_admin();
  select * into d from public.doctors where id = p_doctor for update;
  if d.id is null then
    perform private.fail('not_found');
  end if;
  if d.status <> 'pending' or p_approve is null then
    perform private.fail('invalid_transition');
  end if;
  if p_approve then
    update public.doctors set status = 'approved', status_reason = null, verified_at = private.clock() where id = d.id;
  else
    if v_reason is null then
      perform private.fail('reason_required');
    end if;
    update public.doctors set status = 'rejected', status_reason = v_reason where id = d.id;
  end if;
  perform private.log(case when p_approve then 'doctor_approved' else 'doctor_rejected' end, 'doctor', d.id, v_reason);
end $$;

-- Membekukan menyembunyikan klinik. TODO(Task 10): sekaligus membatalkan janji mendatang dengan alasan
-- "Klinik sedang tidak melayani" (tabel janji belum ada).
create function public.suspend_clinic(p_clinic uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.clinics;
  v_reason text := private.clean(p_reason);
begin
  perform private.require_admin();
  select * into c from public.clinics where id = p_clinic for update;
  if c.id is null then
    perform private.fail('not_found');
  end if;
  if c.status <> 'approved' then
    perform private.fail('invalid_transition');
  end if;
  if v_reason is null then
    perform private.fail('reason_required');
  end if;
  update public.clinics set status = 'suspended', status_reason = v_reason where id = c.id;
  perform private.log('clinic_suspended', 'clinic', c.id, v_reason);
end $$;

-- Aktif kembali: alasan pembekuan dihapus agar tidak ikut terbaca publik.
create function public.reactivate_clinic(p_clinic uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  c public.clinics;
begin
  perform private.require_admin();
  select * into c from public.clinics where id = p_clinic for update;
  if c.id is null then
    perform private.fail('not_found');
  end if;
  if c.status <> 'suspended' then
    perform private.fail('invalid_transition');
  end if;
  update public.clinics set status = 'approved', status_reason = null where id = c.id;
  perform private.log('clinic_reactivated', 'clinic', c.id, private.clean(p_reason));
end $$;

-- Catatan manual admin di log (mis. reset authenticator setelah menelepon klinik).
create function public.add_admin_note(p_target text, p_target_id uuid, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_note text := private.clean(p_note);
begin
  perform private.require_admin();
  if p_target is null or p_target not in ('clinic', 'doctor', 'clinic_change', 'user') then
    perform private.fail('invalid_target');
  end if;
  if v_note is null or char_length(v_note) > 1000 then
    perform private.fail('reason_required');
  end if;
  perform private.log('admin_note', p_target, p_target_id, v_note);
end $$;

-- Profil pasien hanya untuk akun `user` yang tidak memiliki klinik (draf apa pun) dan tidak tertaut sebagai
-- dokter: satu akun satu peran. Baris profil dikunci lebih dulu, sama seperti start_clinic dan
-- accept_doctor_invite, agar urutan serentak tidak bisa melewati pemeriksaan ini.
create or replace function public.complete_profile(p_full_name text, p_phone text, p_consent boolean)
returns public.profiles
language plpgsql security definer set search_path = '' as $$
declare
  v_name text := btrim(regexp_replace(coalesce(p_full_name, ''), '\s+', ' ', 'g'));
  v_phone text := regexp_replace(coalesce(p_phone, ''), '[\s\-().]', '', 'g');
  v_prof public.profiles;
  v_row public.profiles;
begin
  if auth.uid() is null then
    raise exception using errcode = 'P0001', message = 'forbidden';
  end if;
  select * into v_prof from public.profiles where id = auth.uid() for update;
  if v_prof.id is null then
    raise exception using errcode = 'P0001', message = 'forbidden';
  end if;
  if v_prof.role <> 'user'
     or exists (select 1 from public.clinics c where c.owner_id = auth.uid())
     or exists (select 1 from public.doctors d where d.user_id = auth.uid()) then
    raise exception using errcode = 'P0001', message = 'account_in_use';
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
  return v_row;
end $$;
revoke all on function public.complete_profile(text, text, boolean) from public, anon, authenticated;
grant execute on function public.complete_profile(text, text, boolean) to authenticated;

-- Hak eksekusi: dicabut dari semua, lalu diberikan ke authenticated saja (setiap fungsi memeriksa perannya).
revoke all on function public.my_clinic_id(), public.start_clinic(uuid), public.save_clinic_draft(jsonb),
  public.submit_clinic(), public.request_clinic_change(jsonb), public.add_doctor(jsonb),
  public.update_doctor(uuid, jsonb), public.set_doctor_active(uuid, boolean), public.create_doctor_invite(uuid),
  public.accept_doctor_invite(text), public.decide_clinic(uuid, text, text, jsonb),
  public.decide_clinic_change(uuid, boolean, text), public.decide_doctor(uuid, boolean, text),
  public.suspend_clinic(uuid, text), public.reactivate_clinic(uuid, text), public.add_admin_note(text, uuid, text)
  from public, anon, authenticated;
grant execute on function public.my_clinic_id(), public.start_clinic(uuid), public.save_clinic_draft(jsonb),
  public.submit_clinic(), public.request_clinic_change(jsonb), public.add_doctor(jsonb),
  public.update_doctor(uuid, jsonb), public.set_doctor_active(uuid, boolean), public.create_doctor_invite(uuid),
  public.accept_doctor_invite(text), public.decide_clinic(uuid, text, text, jsonb),
  public.decide_clinic_change(uuid, boolean, text), public.decide_doctor(uuid, boolean, text),
  public.suspend_clinic(uuid, text), public.reactivate_clinic(uuid, text), public.add_admin_note(text, uuid, text)
  to authenticated;
