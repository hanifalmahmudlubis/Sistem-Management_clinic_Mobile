-- Perbaikan Tugas 15: entri direktori yang disembunyikan admin (hidden_at) tidak bisa diklaim lewat start_clinic.
-- Galatnya sama dengan entri yang tidak ada atau sudah diklaim (`not_found`), agar tidak membocorkan keberadaannya.
create or replace function public.start_clinic(p_directory_id uuid) returns uuid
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
    select * into v_dir from public.directory_clinics
    where id = p_directory_id and claimed_by is null and hidden_at is null;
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
