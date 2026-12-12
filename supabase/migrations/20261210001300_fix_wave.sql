-- Perbaikan hasil tinjauan akhir v3:
--   * durasi slot bawaan dokter 30 menit (spec §8, PRD): kolom dan add_doctor;
--   * update_doctor: mengganti spesialisasi juga mengembalikan dokter approved/rejected ke pending;
--   * nightly_cleanup: ikut memangkas invite_attempts (lebih tua dari 2 hari);
--   * suspend_clinic menutup laporan terbuka tentang klinik itu; resolve_report tidak gagal bila targetnya
--     sudah tersembunyi/beku (laporan ditutup dengan satu baris log 'report_closed').

alter table public.doctors alter column slot_minutes set default 30;

create or replace function public.add_doctor(p jsonb) returns uuid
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
          coalesce((n ->> 'slot_minutes')::int, 30), n ->> 'bio', 'pending')
  returning id into v_id;
  insert into public.doctor_licenses (doctor_id, email, sip, sip_expires_on)
  values (v_id, n ->> 'email', n ->> 'sip', (n ->> 'sip_expires_on')::date);
  return v_id;
end $$;

-- Mengubah nama, SIP, atau spesialisasi dokter yang sudah diperiksa mengembalikannya ke `pending`;
-- tarif, bio, dan durasi tidak.
create or replace function public.update_doctor(p_doctor uuid, p jsonb) returns void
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
            or (n ? 'specialty_id' and (n ->> 'specialty_id')::int is distinct from d.specialty_id)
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

revoke all on function public.add_doctor(jsonb), public.update_doctor(uuid, jsonb)
  from public, anon, authenticated;
grant execute on function public.add_doctor(jsonb), public.update_doctor(uuid, jsonb) to authenticated;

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
  delete from public.invite_attempts where attempted_at < private.clock() - interval '2 days';
  delete from public.invoice_counters where day < private.today() - 1;
end $$;

revoke all on function private.nightly_cleanup() from public, anon, authenticated;

create or replace function public.suspend_clinic(p_clinic uuid, p_reason text) returns void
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
  -- Laporan terbuka tentang klinik ini (atau ulasannya) selesai dengan pembekuan.
  update public.abuse_reports a set status = 'actioned', resolved_at = private.clock()
  where a.status = 'open' and (a.clinic_id = c.id
        or a.review_id in (select rv.id from public.reviews rv where rv.clinic_id = c.id));
  perform private.log('clinic_suspended', 'clinic', c.id, v_reason);
end $$;

revoke all on function public.suspend_clinic(uuid, text) from public, anon, authenticated;
grant execute on function public.suspend_clinic(uuid, text) to authenticated;

create or replace function public.resolve_report(p_id uuid, p_action text, p_note text) returns void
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
    if exists (select 1 from public.reviews rv where rv.id = r.review_id and rv.hidden_at is not null) then
      -- Sudah disembunyikan (mis. lewat tindakan lain): laporan cukup ditutup.
      perform private.log('report_closed', 'report', r.id, v_note);
    else
      perform private.hide_review_core(r.review_id);
      perform private.log('report_review_hidden', 'review', r.review_id, v_note);
    end if;
    update public.abuse_reports set status = 'actioned', resolved_at = private.clock()
    where status = 'open' and review_id = r.review_id;
  else
    v_clinic := coalesce(r.clinic_id, (select rv.clinic_id from public.reviews rv where rv.id = r.review_id));
    if exists (select 1 from public.clinics c where c.id = v_clinic and c.status = 'suspended') then
      -- Sudah dibekukan: laporan cukup ditutup.
      perform private.log('report_closed', 'report', r.id, v_note);
      update public.abuse_reports a set status = 'actioned', resolved_at = private.clock()
      where a.status = 'open' and (a.clinic_id = v_clinic
            or a.review_id in (select rv.id from public.reviews rv where rv.clinic_id = v_clinic));
    else
      -- suspend_clinic menulis log dan menutup semua laporan terbuka tentang klinik ini.
      perform public.suspend_clinic(v_clinic, v_note);
    end if;
  end if;
end $$;

revoke all on function public.resolve_report(uuid, text, text) from public, anon, authenticated;
grant execute on function public.resolve_report(uuid, text, text) to authenticated;
