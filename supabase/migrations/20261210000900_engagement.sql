-- Favorit, ulasan, dan laporan penyalahgunaan (spec §10).
--
-- Keputusan keamanan:
-- * reviews tidak punya hak tulis untuk peran API. Semua perubahan lewat fungsi definer (add_review, reply_review,
--   hide_review, resolve_report). rating_avg/rating_count klinik dihitung ulang di transaksi yang sama.
-- * Tamu membaca ulasan lewat HAK KOLOM (bukan view): user_id, appointment_id, created_at (jam tepat), dan hidden_at
--   tidak diberikan ke anon/authenticated, jadi tidak bisa dipilih, diurutkan, disaring, maupun diambil lewat embed
--   PostgREST dari tabel lain. Pilihan ini lebih aman daripada view: tidak ada objek kedua yang bisa salah
--   dikonfigurasi (security_invoker, owner view) dan hak kolom berlaku untuk setiap jalur akses.
--   Nama pengulas disamarkan di server ("S*** A***") dari snapshot nama pada janji, dan disimpan sudah samar;
--   nama asli tidak pernah masuk ke tabel ulasan. Tanggal ulasan hanya per hari (posted_on).
-- * Pengulas melihat ulasannya sendiri lewat my_reviews() (definer), karena user_id tidak terbaca lewat tabel.
-- * Favorit: pasien menambah/menghapus lewat PostgREST langsung (RLS: milik sendiri, peran user, klinik approved,
--   maksimal 100). Tidak ada UPDATE. Hanya favorit yang boleh ditulis langsung; ulasan dan laporan tidak.
-- * Laporan: pelapor membaca laporannya sendiri; admin membaca semua tetapi reporter_id tidak diberikan ke API;
--   admin hanya melihat reporter_ref (8 karakter pertama id). Klinik dan dokter tidak membaca laporan.

-- Pembantu --------------------------------------------------------------------------------------------------
-- "Siti Aminah" -> "S*** A***"; maksimal dua kata.
create function private.mask_name(p text) returns text
language sql immutable set search_path = '' as $$
  select coalesce(string_agg(upper(left(x.w, 1)) || '***', ' ' order by x.n), 'P***')
  from (select t.w, t.n from regexp_split_to_table(btrim(coalesce(p, '')), '\s+') with ordinality as t (w, n)
        where t.w <> '' order by t.n limit 2) x
$$;

-- Tabel -----------------------------------------------------------------------------------------------------
create table public.favorites (
  user_id uuid not null references auth.users (id) on delete cascade,
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_id, clinic_id)
);

-- Definer agar kebijakan INSERT favorit tidak membaca tabelnya sendiri (rekursi kebijakan).
create function private.favorites_count(p_user uuid) returns int
language sql stable security definer set search_path = '' as $$
  select count(*)::int from public.favorites f where f.user_id = p_user
$$;
revoke all on function private.favorites_count(uuid) from public, anon, authenticated;
grant execute on function private.favorites_count(uuid) to authenticated;

create table public.reviews (
  id uuid primary key default gen_random_uuid(),
  appointment_id uuid not null unique references public.appointments (id) on delete cascade,
  clinic_id uuid not null references public.clinics (id) on delete cascade,
  user_id uuid not null references auth.users (id) on delete cascade,
  rating int not null check (rating between 1 and 5),
  body text check (body is null or (char_length(body) <= 1000 and body !~ '[[:cntrl:]]')),
  reviewer_name text not null check (char_length(reviewer_name) <= 20),
  reply text check (reply is null or (char_length(reply) between 1 and 1000 and reply !~ '[[:cntrl:]]')),
  replied_at timestamptz,
  hidden_at timestamptz,
  posted_on date not null,
  created_at timestamptz not null default now()
);
create index reviews_clinic_idx on public.reviews (clinic_id, posted_on desc, id) where hidden_at is null;
create index reviews_user_idx on public.reviews (user_id);

create table public.abuse_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references auth.users (id) on delete cascade,
  reporter_ref text generated always as (substr(encode(uuid_send(reporter_id), 'hex'), 1, 8)) stored,
  clinic_id uuid references public.clinics (id) on delete cascade,
  review_id uuid references public.reviews (id) on delete cascade,
  reason text not null check (char_length(reason) between 5 and 500 and reason !~ '[[:cntrl:]]'),
  status text not null default 'open' check (status in ('open', 'dismissed', 'actioned')),
  created_at timestamptz not null default now(),
  resolved_at timestamptz,
  check ((clinic_id is null) <> (review_id is null))
);
create unique index abuse_reports_open_key on public.abuse_reports (reporter_id, coalesce(clinic_id, review_id))
  where status = 'open';
create index abuse_reports_status_idx on public.abuse_reports (status, created_at);
create index abuse_reports_reporter_idx on public.abuse_reports (reporter_id, created_at);

-- RLS dan hak -----------------------------------------------------------------------------------------------
alter table public.favorites enable row level security;
alter table public.reviews enable row level security;
alter table public.abuse_reports enable row level security;
revoke all on table public.favorites, public.reviews, public.abuse_reports from anon, authenticated;

grant select, delete on public.favorites to authenticated;
grant insert (user_id, clinic_id) on public.favorites to authenticated;
create policy favorites_read_own on public.favorites for select to authenticated
  using (user_id = (select auth.uid()));
create policy favorites_delete_own on public.favorites for delete to authenticated
  using (user_id = (select auth.uid()));
create policy favorites_insert_own on public.favorites for insert to authenticated
  with check (user_id = (select auth.uid())
              and (select private.my_role()) = 'user'
              and private.clinic_bookable(clinic_id)
              and private.favorites_count(user_id) < 100);

grant select (id, clinic_id, rating, body, reviewer_name, reply, replied_at, posted_on)
  on public.reviews to anon, authenticated;
grant select (hidden_at) on public.reviews to authenticated;
create policy reviews_read_public on public.reviews for select to anon, authenticated
  using (hidden_at is null and private.clinic_bookable(clinic_id));
create policy reviews_read_admin on public.reviews for select to authenticated
  using ((select private.my_role()) = 'admin');

grant select (id, clinic_id, review_id, reason, status, reporter_ref, created_at, resolved_at)
  on public.abuse_reports to authenticated;
create policy abuse_reports_read_own on public.abuse_reports for select to authenticated
  using (reporter_id = (select auth.uid()));
create policy abuse_reports_read_admin on public.abuse_reports for select to authenticated
  using ((select private.my_role()) = 'admin');

-- Fungsi dalam ------------------------------------------------------------------------------------------------
-- Memanggil ulang rata-rata dan jumlah ulasan yang terlihat. Pemanggil sudah mengunci baris klinik (pernyataan
-- terpisah sebelumnya) agar snapshot pernyataan ini melihat ulasan transaksi serentak yang sudah commit.
create function private.recompute_rating(p_clinic uuid) returns void
language sql set search_path = '' as $$
  update public.clinics c set
    rating_avg = coalesce((select round(avg(r.rating)::numeric, 1) from public.reviews r
                           where r.clinic_id = c.id and r.hidden_at is null), 0),
    rating_count = (select count(*)::int from public.reviews r where r.clinic_id = c.id and r.hidden_at is null)
  where c.id = p_clinic
$$;

-- Menyembunyikan satu ulasan tanpa mencatat log (pemanggil mencatat satu baris sesuai tindakannya).
create function private.hide_review_core(p_review uuid) returns void
language plpgsql set search_path = '' as $$
declare
  v_clinic uuid;
  v_hidden timestamptz;
begin
  select r.clinic_id into v_clinic from public.reviews r where r.id = p_review;
  if v_clinic is null then
    perform private.fail('not_found');
  end if;
  -- Urutan kunci sama dengan add_review: klinik dulu, lalu ulasan.
  perform 1 from public.clinics c where c.id = v_clinic for update;
  select r.hidden_at into v_hidden from public.reviews r where r.id = p_review for update;
  if v_hidden is not null then
    perform private.fail('invalid_transition');
  end if;
  update public.reviews set hidden_at = private.clock() where id = p_review;
  perform private.recompute_rating(v_clinic);
end $$;

revoke all on function private.mask_name(text), private.recompute_rating(uuid), private.hide_review_core(uuid)
  from public, anon, authenticated;

-- Ulasan ------------------------------------------------------------------------------------------------------
create function public.add_review(p_appointment uuid, p_rating int, p_body text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  a public.appointments;
  v_body text := private.clean(p_body);
  v_id uuid;
begin
  if auth.uid() is null or private.my_role() is distinct from 'user' then
    perform private.fail('forbidden');
  end if;
  select * into a from public.appointments where id = p_appointment;
  if a.id is null or a.patient_id is distinct from auth.uid() then
    perform private.fail('forbidden');
  end if;
  if a.status <> 'completed' or a.completed_at is null then
    perform private.fail('not_completed');
  end if;
  -- Hari ke-30 (WIB) setelah selesai masih boleh; hari ke-31 ditutup.
  if private.today() > private.wib_date(a.completed_at) + 30 then
    perform private.fail('review_closed');
  end if;
  if p_rating is null or p_rating not between 1 and 5 then
    perform private.fail('invalid_rating');
  end if;
  if (p_body is not null and char_length(p_body) > 4000) or char_length(coalesce(v_body, '')) > 1000
     or coalesce(v_body, '') ~ '[[:cntrl:]]' then
    perform private.fail('invalid_review');
  end if;

  perform 1 from public.clinics c where c.id = a.clinic_id for update;
  if exists (select 1 from public.reviews r where r.appointment_id = a.id) then
    perform private.fail('already_reviewed');
  end if;
  insert into public.reviews (appointment_id, clinic_id, user_id, rating, body, reviewer_name, posted_on, created_at)
  values (a.id, a.clinic_id, a.patient_id, p_rating, v_body, private.mask_name(a.patient_name),
          private.today(), private.clock())
  returning id into v_id;
  perform private.recompute_rating(a.clinic_id);
  return v_id;
end $$;

-- Ulasan milik pemanggil (user_id tidak terbaca lewat tabel).
create function public.my_reviews()
returns table (id uuid, appointment_id uuid, clinic_id uuid, rating int, body text, reply text, hidden boolean,
               posted_on date)
language sql stable security definer set search_path = '' as $$
  select r.id, r.appointment_id, r.clinic_id, r.rating, r.body, r.reply, r.hidden_at is not null, r.posted_on
  from public.reviews r
  where r.user_id = auth.uid() and private.my_role() = 'user'
  order by r.posted_on desc, r.id
$$;

create function public.reply_review(p_review uuid, p_reply text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_clinic uuid := private.my_active_clinic();
  v_reply text := private.clean(p_reply);
  r public.reviews;
begin
  if v_clinic is null then
    perform private.fail('forbidden');
  end if;
  select * into r from public.reviews where id = p_review for update;
  if r.id is null or r.clinic_id <> v_clinic or r.hidden_at is not null then
    perform private.fail('forbidden');
  end if;
  if v_reply is null or char_length(p_reply) > 4000 or char_length(v_reply) > 1000 or v_reply ~ '[[:cntrl:]]' then
    perform private.fail('invalid_reply');
  end if;
  if r.reply is not null then
    perform private.fail('already_replied');
  end if;
  update public.reviews set reply = v_reply, replied_at = private.clock() where id = r.id;
end $$;

create function public.hide_review(p_review uuid, p_reason text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  v_reason text := private.clean(p_reason);
begin
  perform private.require_admin();
  if v_reason is null or char_length(v_reason) < 5 or char_length(v_reason) > 500 then
    perform private.fail('reason_required');
  end if;
  perform private.hide_review_core(p_review);
  perform private.log('review_hidden', 'review', p_review, v_reason);
end $$;

-- Laporan -----------------------------------------------------------------------------------------------------
create function public.report(p_clinic uuid, p_review uuid, p_reason text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare
  v_uid uuid := auth.uid();
  v_reason text := private.clean(p_reason);
  v_id uuid;
begin
  if v_uid is null or private.my_role() is distinct from 'user' then
    perform private.fail('forbidden');
  end if;
  if (p_clinic is null) = (p_review is null) then
    perform private.fail('invalid_target');
  end if;
  if v_reason is null or char_length(p_reason) > 2000 or char_length(v_reason) not between 5 and 500
     or v_reason ~ '[[:cntrl:]]' then
    perform private.fail('invalid_reason');
  end if;
  -- Kunci baris profil: dua laporan serentak tidak bisa sama-sama lolos batas harian.
  perform 1 from public.profiles p where p.id = v_uid for update;
  if p_clinic is not null then
    if not private.clinic_bookable(p_clinic) then
      perform private.fail('not_found');
    end if;
  elsif not exists (select 1 from public.reviews r
                    where r.id = p_review and r.hidden_at is null and private.clinic_bookable(r.clinic_id)) then
    perform private.fail('not_found');
  end if;
  if exists (select 1 from public.abuse_reports a
             where a.reporter_id = v_uid and a.status = 'open' and coalesce(a.clinic_id, a.review_id) = coalesce(p_clinic, p_review)) then
    perform private.fail('already_reported');
  end if;
  if (select count(*) from public.abuse_reports a
      where a.reporter_id = v_uid and a.created_at >= private.wib_ts(private.today(), '00:00')) >= 10 then
    perform private.fail('too_many_reports');
  end if;
  insert into public.abuse_reports (reporter_id, clinic_id, review_id, reason, created_at)
  values (v_uid, p_clinic, p_review, v_reason, private.clock())
  returning id into v_id;
  return v_id;
end $$;

-- Tindakan admin atas laporan. Setiap pemanggilan menulis tepat satu baris log:
--   dismiss -> report_dismissed; hide_review -> report_review_hidden; suspend_clinic -> clinic_suspended
--   (dicatat oleh suspend_clinic yang sudah ada, dengan alasan dari catatan ini).
create function public.resolve_report(p_id uuid, p_action text, p_note text) returns void
language plpgsql security definer set search_path = '' as $$
declare
  r public.abuse_reports;
  v_note text := private.clean(p_note);
  v_clinic uuid;
begin
  perform private.require_admin();
  select * into r from public.abuse_reports where id = p_id for update;
  if r.id is null then
    perform private.fail('not_found');
  end if;
  if r.status <> 'open' then
    perform private.fail('invalid_transition');
  end if;
  if p_action is null or p_action not in ('dismiss', 'hide_review', 'suspend_clinic') then
    perform private.fail('invalid_action');
  end if;
  if p_action = 'hide_review' and r.review_id is null then
    perform private.fail('invalid_action');
  end if;
  if v_note is not null and char_length(v_note) > 500 then
    perform private.fail('reason_required');
  end if;
  if p_action <> 'dismiss' and (v_note is null or char_length(v_note) < 5) then
    perform private.fail('reason_required');
  end if;

  if p_action = 'dismiss' then
    update public.abuse_reports set status = 'dismissed', resolved_at = private.clock() where id = r.id;
    perform private.log('report_dismissed', 'report', r.id, v_note);
  elsif p_action = 'hide_review' then
    perform private.hide_review_core(r.review_id);
    perform private.log('report_review_hidden', 'review', r.review_id, v_note);
    update public.abuse_reports set status = 'actioned', resolved_at = private.clock()
    where status = 'open' and review_id = r.review_id;
  else
    v_clinic := coalesce(r.clinic_id, (select rv.clinic_id from public.reviews rv where rv.id = r.review_id));
    perform public.suspend_clinic(v_clinic, v_note);
    update public.abuse_reports a set status = 'actioned', resolved_at = private.clock()
    where a.status = 'open' and (a.clinic_id = v_clinic
          or a.review_id in (select rv.id from public.reviews rv where rv.clinic_id = v_clinic));
  end if;
end $$;

revoke all on function public.add_review(uuid, int, text), public.my_reviews(), public.reply_review(uuid, text),
  public.hide_review(uuid, text), public.report(uuid, uuid, text), public.resolve_report(uuid, text, text)
  from public, anon, authenticated;
grant execute on function public.add_review(uuid, int, text), public.my_reviews(), public.reply_review(uuid, text),
  public.hide_review(uuid, text), public.report(uuid, uuid, text), public.resolve_report(uuid, text, text)
  to authenticated;
