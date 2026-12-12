-- Laporan klinik (spec §10): angka janji dan pendapatan per dokter untuk klinik pemanggil.
--
-- Keputusan:
-- * Hanya klinik milik pemanggil pada sesi kuat (private.my_clinic()). Klinik yang dibekukan TETAP mendapat
--   angkanya (riwayat baca-saja); peran lain dan tamu ditolak `forbidden`.
-- * Satu baris per dokter klinik, termasuk dokter dengan semua angka nol (agar daftar tidak berubah-ubah
--   mengikuti rentang). Urutan: nama dokter, lalu id.
-- * Janji dihitung menurut hari WIB tanggal mulainya, kedua ujung rentang termasuk. Janji kunjungan
--   langsung ikut terhitung. `total` mencakup semua status (juga yang masih terjadwal).
-- * paid_total menjumlahkan tagihan `paid` yang hari WIB paid_at-nya dalam rentang, dikaitkan ke dokter pada janji
--   tagihan itu (bukan ke tanggal janji). Tagihan `void` dan `unpaid` tidak dihitung. Setiap tagihan selalu punya
--   janji (appointment_id wajib), jadi tidak ada baris "tanpa dokter".
-- * Hanya angka agregat: tidak ada nama pasien, diagnosis, keluhan, atau resep.
-- * Rentang maksimal 366 hari (`range_too_long`); p_from > p_to atau tanggal kosong/tak hingga -> `invalid_range`.

create function public.clinic_report(p_from date, p_to date)
returns table (doctor_id uuid, doctor_name text, total int, completed int, cancelled int, no_show int, paid_total bigint)
language plpgsql stable security definer set search_path = '' as $$
#variable_conflict use_column
declare
  v_clinic uuid := private.my_clinic();
  v_start timestamptz;
  v_end timestamptz;
begin
  if v_clinic is null then
    perform private.fail('forbidden');
  end if;
  if p_from is null or p_to is null or p_from > p_to
     or p_from in ('-infinity'::date, 'infinity'::date) or p_to in ('-infinity'::date, 'infinity'::date) then
    perform private.fail('invalid_range');
  end if;
  if p_to - p_from > 365 then
    perform private.fail('range_too_long');
  end if;
  v_start := p_from::timestamp at time zone 'Asia/Jakarta';
  v_end := (p_to + 1)::timestamp at time zone 'Asia/Jakarta';

  return query
  select d.id, d.name,
         coalesce(a.total, 0), coalesce(a.completed, 0), coalesce(a.cancelled, 0), coalesce(a.no_show, 0),
         coalesce(p.paid_total, 0)::bigint
  from public.doctors d
  left join (
    select ap.doctor_id,
           count(*)::int as total,
           (count(*) filter (where ap.status = 'completed'))::int as completed,
           (count(*) filter (where ap.status = 'cancelled'))::int as cancelled,
           (count(*) filter (where ap.status = 'no_show'))::int as no_show
    from public.appointments ap
    where ap.clinic_id = v_clinic and ap.starts_at >= v_start and ap.starts_at < v_end
    group by ap.doctor_id
  ) a on a.doctor_id = d.id
  left join (
    select ap.doctor_id, sum(i.total) as paid_total
    from public.invoices i
    join public.appointments ap on ap.id = i.appointment_id
    where i.clinic_id = v_clinic and ap.clinic_id = v_clinic and i.status = 'paid'
      and i.paid_at >= v_start and i.paid_at < v_end
    group by ap.doctor_id
  ) p on p.doctor_id = d.id
  where d.clinic_id = v_clinic
  order by d.name, d.id;
end $$;

revoke all on function public.clinic_report(date, date) from public, anon, authenticated;
grant execute on function public.clinic_report(date, date) to authenticated;
