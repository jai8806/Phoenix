-- Phoenix: paperwork for every cadet (run after the earlier migrations)
--
-- Decided by the unit: every cadet can make nominal rolls and camp documents,
-- so every member of the unit can READ the unit's cadet records (including
-- Aadhaar, bank and address details). Adding, editing and removing records
-- stays with the ANO, CSUO and SUO.

drop policy if exists "command reads cadet records" on cadet_records;
drop policy if exists "unit reads cadet records" on cadet_records;
create policy "unit reads cadet records" on cadet_records for select
  using (unit_id = my_unit_id());

-- The short cadet list (name, rank, regt no, wing, year) for any member.
create or replace function public.unit_cadet_list()
returns table (id uuid, regt_no text, name text, rank text, wing text, enrol_year smallint)
language sql stable security definer set search_path = public as $$
  select r.id, r.regt_no, r.name, r.rank, r.wing, r.enrol_year
  from cadet_records r
  where my_unit_id() is not null and r.unit_id = my_unit_id()
  order by r.enrol_year desc, r.wing, r.regt_no
$$;
grant execute on function public.unit_cadet_list() to authenticated;
