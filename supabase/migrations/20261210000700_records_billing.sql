-- Rekam medis tertutup dan catatan tagihan (spec §5 matriks data, §9).
--
-- Pembaca rekam medis (medical_records, record_addenda) HANYA:
--   * pasien pemiliknya (patient_id = auth.uid()), kapan pun, termasuk bila klinik kemudian dibekukan;
--   * dokter penulisnya (author_id = auth.uid()) pada sesi kuat. Memakai private.my_doctor(), bukan
--     my_active_doctor(), agar dokter nonaktif/klinik beku tetap membaca tulisannya. Tidak terikat jendela 24 jam.
-- Klinik, admin, dokter lain (klinik sama atau lain), dan tamu: nol baris. Tidak ada fungsi yang mengembalikan isi
-- rekam medis, dan tagihan tidak menyimpan diagnosis/resep, jadi tidak ada jalur lewat join/sematan/fungsi.
--
-- Menulis: hanya submit_record/add_addendum (dokter approved di klinik approved, sesi kuat). Tidak ada hak
-- INSERT/UPDATE/DELETE untuk peran API; trigger menolak ubah/hapus bahkan oleh pemilik database. Koreksi = catatan
-- tambahan oleh penulis.
--
-- Tagihan: catatan pembayaran di klinik. Total dihitung server dari rincian (total kiriman klien diabaikan). Status
-- unpaid -> paid | void, paid -> void (dengan alasan). Lunas dan batal tidak bisa diubah (trigger). Nomor
-- INV-YYYYMMDD-NNN per klinik per hari WIB dari tabel penghitung (upsert = kunci baris sampai commit), jadi pembuatan
-- serentak diserialkan per klinik per hari; indeks unik (clinic_id, number) sebagai pengaman terakhir.
-- Pembaca tagihan: klinik approved pemiliknya dan pasiennya. Dokter dan admin nol baris.
--
-- Batas ukuran (paket gratis 500 MB): isian rekam medis maks. 4000 karakter, resep maks. 30 baris, catatan tambahan
-- maks. 20 per rekam medis, rincian tagihan maks. 30, layanan maks. 200 per klinik.

-- Tabel ---------------------------------------------------------------------------------------------------
create table public.medical_records (
  id uuid primary key default gen_random_uuid(),
  appointment_id uuid not null unique references public.appointments (id) on delete restrict,
  author_id uuid not null references auth.users (id) on delete restrict,
  patient_id uuid references auth.users (id) on delete set null,  -- null: kunjungan tanpa akun / akun dihapus
  -- Salinan saat kunjungan; tetap terbaca walau nama berubah atau akun dihapus.
  patient_name text not null check (char_length(patient_name) between 1 and 100),
  doctor_name text not null check (char_length(doctor_name) between 1 and 120),
  clinic_name text not null check (char_length(clinic_name) between 1 and 120),
  subjective text check (subjective is null or char_length(subjective) <= 4000),
  objective text check (objective is null or char_length(objective) <= 4000),
  assessment text not null check (char_length(btrim(assessment)) between 1 and 4000),
  plan text check (plan is null or char_length(plan) <= 4000),
  -- [{name, dose, instructions}]
  prescriptions jsonb not null default '[]' check (
    case when jsonb_typeof(prescriptions) = 'array' then jsonb_array_length(prescriptions) <= 30 else false end),
  patient_note text check (patient_note is null or char_length(patient_note) <= 4000),
  created_at timestamptz not null default now()
);
create index medical_records_patient_idx on public.medical_records (patient_id, created_at desc);
create index medical_records_author_idx on public.medical_records (author_id, created_at desc);

create table public.record_addenda (
  id uuid primary key default gen_random_uuid(),
  record_id uuid not null references public.medical_records (id) on delete restrict,
  author_id uuid not null references auth.users (id) on delete restrict,
  body text not null check (char_length(btrim(body)) between 1 and 4000),
  created_at timestamptz not null default now()
);
create index record_addenda_record_idx on public.record_addenda (record_id, created_at);

-- Daftar tarif klinik.
create table public.services (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  name text not null check (char_length(btrim(name)) between 2 and 100),
  price int not null check (price between 0 and 100000000),
  active boolean not null default true
);
create unique index services_clinic_name_key on public.services (clinic_id, lower(btrim(name)));

create table public.invoices (
  id uuid primary key default gen_random_uuid(),
  clinic_id uuid not null references public.clinics (id) on delete restrict,
  appointment_id uuid not null references public.appointments (id) on delete restrict,
  patient_id uuid references auth.users (id) on delete set null,
  patient_name text not null check (char_length(patient_name) between 1 and 100),
  number text not null check (number ~ '^INV-[0-9]{8}-[0-9]{3,}$'),
  status text not null default 'unpaid' check (status in ('unpaid', 'paid', 'void')),
  method text check (method is null or method in ('cash', 'transfer', 'qris', 'debit')),
  total bigint not null check (total >= 0),
  void_reason text check (void_reason is null or char_length(void_reason) between 5 and 300),
  paid_at timestamptz,
  created_at timestamptz not null default now(),
  constraint invoices_number_key unique (clinic_id, number),
  check (status <> 'unpaid' or (method is null and paid_at is null and void_reason is null)),
  check (status <> 'paid' or (method is not null and paid_at is not null and void_reason is null)),
  check (status <> 'void' or void_reason is not null)
);
-- Satu tagihan aktif per janji; yang dibatalkan boleh diganti.
create unique index invoices_active_appointment_key on public.invoices (appointment_id) where status <> 'void';
create index invoices_clinic_idx on public.invoices (clinic_id, created_at desc);
create index invoices_patient_idx on public.invoices (patient_id, created_at desc);

create table public.invoice_items (
  id bigint generated always as identity primary key,  -- urutan sisip = urutan tampil
  invoice_id uuid not null references public.invoices (id) on delete restrict,
  name text not null check (char_length(name) between 1 and 100),
  price int not null check (price between 0 and 100000000),
  qty int not null check (qty between 1 and 1000)
);
create index invoice_items_invoice_idx on public.invoice_items (invoice_id);

-- Penghitung nomor tagihan per klinik per hari WIB (tanpa hak API).
create table public.invoice_counters (
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  day date not null,
  last_no int not null check (last_no >= 1),
  primary key (clinic_id, day)
);

-- Trigger: rekam medis dan tagihan tidak bisa diubah ---------------------------------------------------
-- Satu-satunya perubahan yang lolos: patient_id menjadi null karena akun pasien dihapus (on delete set null).
create function private.records_immutable() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE' and tg_table_name = 'medical_records' then
    if new.patient_id is null and (to_jsonb(new) - 'patient_id') = (to_jsonb(old) - 'patient_id') then
      return new;
    end if;
  end if;
  raise exception using errcode = 'P0001', message = 'forbidden';
end $$;

create trigger medical_records_immutable before update or delete on public.medical_records
  for each row execute function private.records_immutable();
create trigger medical_records_no_truncate before truncate on public.medical_records
  for each statement execute function private.records_immutable();
create trigger record_addenda_immutable before update or delete on public.record_addenda
  for each row execute function private.records_immutable();
create trigger record_addenda_no_truncate before truncate on public.record_addenda
  for each statement execute function private.records_immutable();
create trigger invoice_items_immutable before update or delete on public.invoice_items
  for each row execute function private.records_immutable();
create trigger invoice_items_no_truncate before truncate on public.invoice_items
  for each statement execute function private.records_immutable();

-- Tagihan: unpaid -> paid (metode + jam) | void (alasan); paid -> void (metode/jam tetap). Kolom inti tidak pernah
-- berubah; patient_id hanya boleh menjadi null (akun dihapus). Tidak pernah dihapus.
create function private.invoices_guard() returns trigger
language plpgsql set search_path = '' as $$
begin
  if tg_op = 'UPDATE'
     and (new.id, new.clinic_id, new.appointment_id, new.patient_name, new.number, new.total, new.created_at)
         is not distinct from (old.id, old.clinic_id, old.appointment_id, old.patient_name, old.number, old.total,
                               old.created_at)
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

create trigger invoices_guard before update or delete on public.invoices
  for each row execute function private.invoices_guard();
create trigger invoices_no_truncate before truncate on public.invoices
  for each statement execute function private.records_immutable();

-- Maksimal 200 layanan per klinik. Kunci advisory per klinik agar sisipan serentak tidak melewati batas.
create function private.services_limit() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  perform pg_advisory_xact_lock(hashtext('klinikku.services'), hashtext(new.clinic_id::text));
  if (select count(*) from public.services s where s.clinic_id = new.clinic_id) >= 200 then
    raise exception using errcode = 'P0001', message = 'service_limit';
  end if;
  return new;
end $$;

create trigger services_limit before insert on public.services
  for each row execute function private.services_limit();

-- Pembantu ------------------------------------------------------------------------------------------------
-- Satu isian teks dari objek jsonb: string atau null; spasi/baris kosong di tepi dibuang (baris baru di tengah
-- dipertahankan); kosong menjadi null; lebih dari p_max karakter -> invalid_payload.
create function private.record_text(p jsonb, p_key text, p_max int) returns text
language plpgsql immutable set search_path = '' as $$
declare
  v text;
begin
  if p -> p_key is null or jsonb_typeof(p -> p_key) = 'null' then
    return null;
  end if;
  if jsonb_typeof(p -> p_key) <> 'string' then
    perform private.fail('invalid_payload');
  end if;
  v := nullif(btrim(p ->> p_key, E' \t\r\n'), '');
  if char_length(v) > p_max then
    perform private.fail('invalid_payload');
  end if;
  return v;
end $$;

-- Penghitung lama dibersihkan setiap malam (nomor memuat tanggal, jadi tidak bisa bentrok).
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
  delete from public.invoice_counters where day < private.today() - 1;
end $$;

revoke all on function private.records_immutable(), private.invoices_guard(), private.services_limit(),
  private.record_text(jsonb, text, int), private.nightly_cleanup()
  from public, anon, authenticated;

-- RLS dan hak ---------------------------------------------------------------------------------------------
alter table public.medical_records enable row level security;
alter table public.record_addenda enable row level security;
alter table public.services enable row level security;
alter table public.invoices enable row level security;
alter table public.invoice_items enable row level security;
alter table public.invoice_counters enable row level security;
revoke all on table public.medical_records, public.record_addenda, public.services, public.invoices,
  public.invoice_items, public.invoice_counters from anon, authenticated;
revoke all on sequence public.invoice_items_id_seq from anon, authenticated;

-- medical_records / record_addenda: baca saja (pasien pemilik, dokter penulis pada sesi kuat).
grant select on public.medical_records, public.record_addenda to authenticated;
create policy medical_records_read_patient on public.medical_records for select to authenticated
  using (patient_id = (select auth.uid()));
create policy medical_records_read_author on public.medical_records for select to authenticated
  using (author_id = (select auth.uid()) and (select private.my_doctor()) is not null);
create policy record_addenda_read on public.record_addenda for select to authenticated
  using (exists (
    select 1 from public.medical_records r
    where r.id = record_addenda.record_id
      and (r.patient_id = (select auth.uid())
           or (r.author_id = (select auth.uid()) and (select private.my_doctor()) is not null))));

-- services: klinik pemilik membaca; klinik approved (sesi kuat) menambah/mengubah. Tidak dihapus (nonaktifkan).
grant select, insert (clinic_id, name, price, active), update (name, price, active) on public.services to authenticated;
create policy services_read_owner on public.services for select to authenticated
  using (clinic_id = (select private.my_clinic()));
create policy services_insert_owner on public.services for insert to authenticated
  with check (clinic_id = (select private.my_active_clinic()));
create policy services_update_owner on public.services for update to authenticated
  using (clinic_id = (select private.my_active_clinic()))
  with check (clinic_id = (select private.my_active_clinic()));

-- invoices / invoice_items: baca saja (klinik approved pemilik, pasien). Tulis hanya lewat fungsi.
grant select on public.invoices, public.invoice_items to authenticated;
create policy invoices_read_clinic on public.invoices for select to authenticated
  using (clinic_id = (select private.my_active_clinic()));
create policy invoices_read_patient on public.invoices for select to authenticated
  using (patient_id = (select auth.uid()));
create policy invoice_items_read on public.invoice_items for select to authenticated
  using (exists (
    select 1 from public.invoices i
    where i.id = invoice_items.invoice_id
      and (i.clinic_id = (select private.my_active_clinic()) or i.patient_id = (select auth.uid()))));

-- invoice_counters: tanpa hak API sama sekali.

-- Fungsi dokter -------------------------------------------------------------------------------------------

-- Mengirim rekam medis (SOAP + resep) untuk janji yang sedang diperiksa, lalu menyelesaikan janji (status
-- completed, completed_at jam server) dan memperbarui antrean (trigger queue) dalam transaksi yang sama.
-- p: {subjective, objective, assessment (wajib), plan, patient_note, prescriptions: [{name, dose, instructions}]}.
-- Kirim ulang -> already_completed (baris janji dikunci, dan rekam medis unik per janji).
create function public.submit_record(p_appointment uuid, p jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_doctor uuid := private.my_active_doctor();
  a public.appointments;
  e jsonb;
  v_rx jsonb := '[]';
  v_assessment text;
  v_id uuid;
begin
  if v_doctor is null then
    perform private.fail('forbidden');
  end if;
  -- Urutan kunci sama dengan call_next/skip_patient: dokter -> janji -> queue_states.
  perform 1 from public.doctors where id = v_doctor for no key update;
  select * into a from public.appointments where id = p_appointment and doctor_id = v_doctor for update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status = 'completed' or exists (select 1 from public.medical_records r where r.appointment_id = a.id) then
    perform private.fail('already_completed');
  end if;
  if a.status <> 'in_progress' then
    perform private.fail('invalid_transition');
  end if;

  if p is null or jsonb_typeof(p) <> 'object' then
    perform private.fail('invalid_payload');
  end if;
  if exists (select 1 from jsonb_object_keys(p) k
             where k not in ('subjective', 'objective', 'assessment', 'plan', 'patient_note', 'prescriptions')) then
    perform private.fail('invalid_payload');
  end if;
  if jsonb_typeof(p -> 'prescriptions') is distinct from 'null' and p -> 'prescriptions' is not null then
    if jsonb_typeof(p -> 'prescriptions') <> 'array' or jsonb_array_length(p -> 'prescriptions') > 30 then
      perform private.fail('invalid_payload');
    end if;
    for e in select x from jsonb_array_elements(p -> 'prescriptions') as t (x) loop
      if jsonb_typeof(e) <> 'object' then
        perform private.fail('invalid_payload');
      end if;
      if exists (select 1 from jsonb_object_keys(e) k where k not in ('name', 'dose', 'instructions'))
         or private.record_text(e, 'name', 200) is null then
        perform private.fail('invalid_payload');
      end if;
      v_rx := v_rx || jsonb_build_array(jsonb_build_object(
        'name', private.record_text(e, 'name', 200),
        'dose', private.record_text(e, 'dose', 200),
        'instructions', private.record_text(e, 'instructions', 500)));
    end loop;
  end if;
  -- Semua isian teks diperiksa (tipe dan panjang) sebelum diagnosis wajib.
  perform private.record_text(p, k, 4000) from unnest(array['subjective', 'objective', 'plan', 'patient_note']) k;
  v_assessment := private.record_text(p, 'assessment', 4000);
  if v_assessment is null then
    perform private.fail('assessment_required');
  end if;

  insert into public.medical_records (appointment_id, author_id, patient_id, patient_name, doctor_name, clinic_name,
    subjective, objective, assessment, plan, prescriptions, patient_note, created_at)
  select a.id, auth.uid(), a.patient_id, a.patient_name, d.name, c.name,
    private.record_text(p, 'subjective', 4000), private.record_text(p, 'objective', 4000), v_assessment,
    private.record_text(p, 'plan', 4000), v_rx, private.record_text(p, 'patient_note', 4000), private.clock()
  from public.doctors d join public.clinics c on c.id = d.clinic_id
  where d.id = v_doctor
  returning id into v_id;

  update public.appointments set status = 'completed', completed_at = private.clock() where id = a.id;
  return v_id;
end $$;

-- Catatan tambahan (koreksi) oleh penulis rekam medis. Maksimal 20 per rekam medis.
create function public.add_addendum(p_record uuid, p_body text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_body text := nullif(btrim(coalesce(p_body, ''), E' \t\r\n'), '');
  r public.medical_records;
  v_id uuid;
begin
  if private.my_active_doctor() is null then
    perform private.fail('forbidden');
  end if;
  -- Kunci baris (tanpa mengubahnya) agar batas jumlah tidak terlewati oleh kiriman serentak.
  select * into r from public.medical_records where id = p_record and author_id = auth.uid() for no key update;
  if r.id is null then
    perform private.fail('not_found');
  end if;
  if v_body is null or char_length(v_body) > 4000 then
    perform private.fail('invalid_payload');
  end if;
  if (select count(*) from public.record_addenda x where x.record_id = r.id) >= 20 then
    perform private.fail('addendum_limit');
  end if;
  insert into public.record_addenda (record_id, author_id, body, created_at)
  values (r.id, auth.uid(), v_body, private.clock())
  returning id into v_id;
  return v_id;
end $$;

-- Fungsi klinik (approved, sesi kuat) ---------------------------------------------------------------------

-- Membuat tagihan untuk janji klinik sendiri yang sudah check-in/diperiksa/selesai.
-- p_items: [{name, price, qty}] (maks. 30); harga bulat 0..100.000.000, jumlah bulat 1..1000. Kunci `total` pada
-- rincian diterima tetapi diabaikan; total selalu dihitung di sini.
create function public.create_invoice(p_appointment uuid, p_items jsonb) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  v_day date := private.today();
  a public.appointments;
  e jsonb;
  v_total bigint := 0;
  v_no int;
  v_id uuid;
begin
  -- Baris janji dikunci agar dua tagihan serentak untuk janji yang sama tidak lolos bersamaan.
  select * into a from public.appointments where id = p_appointment and clinic_id = v_clinic for no key update;
  if a.id is null then
    perform private.fail('not_found');
  end if;
  if a.status not in ('checked_in', 'in_progress', 'completed') then
    perform private.fail('invalid_transition');
  end if;

  if p_items is null or jsonb_typeof(p_items) <> 'array' or jsonb_array_length(p_items) not between 1 and 30 then
    perform private.fail('invalid_items');
  end if;
  for e in select x from jsonb_array_elements(p_items) as t (x) loop
    if jsonb_typeof(e) <> 'object' then
      perform private.fail('invalid_items');
    end if;
    if exists (select 1 from jsonb_object_keys(e) k where k not in ('name', 'price', 'qty', 'total')) then
      perform private.fail('invalid_items');
    end if;
    if jsonb_typeof(e -> 'name') is distinct from 'string'
       or char_length(coalesce(private.clean(e ->> 'name'), '')) not between 1 and 100 then
      perform private.fail('invalid_items');
    end if;
    -- Teks angka diperiksa dulu (bulat, panjang terbatas) sebelum di-cast: tanpa pecahan, minus, atau luapan.
    if jsonb_typeof(e -> 'price') is distinct from 'number' or (e ->> 'price') !~ '^[0-9]{1,9}$'
       or jsonb_typeof(e -> 'qty') is distinct from 'number' or (e ->> 'qty') !~ '^[0-9]{1,4}$' then
      perform private.fail('invalid_items');
    end if;
    if (e ->> 'price')::int > 100000000 or (e ->> 'qty')::int not between 1 and 1000 then
      perform private.fail('invalid_items');
    end if;
    v_total := v_total + (e ->> 'price')::bigint * (e ->> 'qty')::bigint;
  end loop;

  if exists (select 1 from public.invoices i where i.appointment_id = a.id and i.status <> 'void') then
    perform private.fail('invoice_exists');
  end if;

  -- Upsert mengunci baris penghitung sampai transaksi selesai: pembuat serentak di klinik dan hari yang sama
  -- menunggu, lalu membaca nilai yang sudah di-commit.
  insert into public.invoice_counters (clinic_id, day, last_no) values (v_clinic, v_day, 1)
  on conflict (clinic_id, day) do update set last_no = public.invoice_counters.last_no + 1
  returning last_no into v_no;

  insert into public.invoices (clinic_id, appointment_id, patient_id, patient_name, number, total, created_at)
  values (v_clinic, a.id, a.patient_id, a.patient_name,
    'INV-' || to_char(v_day, 'YYYYMMDD') || '-' || case when v_no < 1000 then lpad(v_no::text, 3, '0') else v_no::text end,
    v_total, private.clock())
  returning id into v_id;

  insert into public.invoice_items (invoice_id, name, price, qty)
  select v_id, private.clean(x ->> 'name'), (x ->> 'price')::int, (x ->> 'qty')::int
  from jsonb_array_elements(p_items) with ordinality as t (x, ord)
  order by ord;
  return v_id;
end $$;

-- Mencatat pelunasan. Metode: cash | transfer | qris | debit.
create function public.pay_invoice(p_id uuid, p_method text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  i public.invoices;
begin
  select * into i from public.invoices where id = p_id and clinic_id = v_clinic for update;
  if i.id is null then
    perform private.fail('not_found');
  end if;
  if p_method is null or p_method not in ('cash', 'transfer', 'qris', 'debit') then
    perform private.fail('invalid_method');
  end if;
  if i.status <> 'unpaid' then
    perform private.fail('invalid_transition');
  end if;
  update public.invoices set status = 'paid', method = p_method, paid_at = private.clock() where id = i.id;
end $$;

-- Membatalkan tagihan (belum lunas atau lunas) dengan alasan 5..300 karakter. Janji lalu bisa ditagih ulang.
create function public.void_invoice(p_id uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.require_clinic();
  v_reason text := private.clean(p_reason);
  i public.invoices;
begin
  select * into i from public.invoices where id = p_id and clinic_id = v_clinic for update;
  if i.id is null then
    perform private.fail('not_found');
  end if;
  if v_reason is null then
    perform private.fail('reason_required');
  end if;
  if char_length(v_reason) < 5 then
    perform private.fail('reason_too_short');
  end if;
  if char_length(v_reason) > 300 then
    perform private.fail('invalid_payload');
  end if;
  if i.status not in ('unpaid', 'paid') then
    perform private.fail('invalid_transition');
  end if;
  update public.invoices set status = 'void', void_reason = v_reason where id = i.id;
  -- Alasan tidak disalin ke log admin (bisa memuat data pasien); cukup siapa dan tagihan mana.
  perform private.log('invoice_voided', 'invoice', i.id, null);
end $$;

-- Hak eksekusi --------------------------------------------------------------------------------------------
revoke all on function public.submit_record(uuid, jsonb), public.add_addendum(uuid, text),
  public.create_invoice(uuid, jsonb), public.pay_invoice(uuid, text), public.void_invoice(uuid, text)
  from public, anon, authenticated;
grant execute on function public.submit_record(uuid, jsonb), public.add_addendum(uuid, text),
  public.create_invoice(uuid, jsonb), public.pay_invoice(uuid, text), public.void_invoice(uuid, text)
  to authenticated;
