-- Phoenix: parade state (run after the earlier migrations)
--
-- Attendance at a parade or event, per cadet on the unit's records:
-- present, absent, or away at a camp (counted as present, shown as "+1").
-- Any senior cadet or the ANO can take attendance (the CSM keeps the parade
-- state); they see only name, rank, regimental number, wing and batch, never
-- the private details in cadet_records.

create or replace function public.unit_cadet_list()
returns table (id uuid, regt_no text, name text, rank text, wing text, enrol_year smallint)
language sql stable security definer set search_path = public as $$
  select r.id, r.regt_no, r.name, r.rank, r.wing, r.enrol_year
  from cadet_records r
  where is_unit_admin() and r.unit_id = my_unit_id()
  order by r.enrol_year desc, r.wing, r.regt_no
$$;
grant execute on function public.unit_cadet_list() to authenticated;

-- Is this record one of the caller's unit's cadets? (Without reading the record.)
create or replace function public.is_unit_cadet_record(rid uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from cadet_records where id = rid and unit_id = my_unit_id())
$$;

create table if not exists attendance_marks (
  event_id uuid not null references calendar_events (id) on delete cascade,
  record_id uuid not null references cadet_records (id) on delete cascade,
  status text not null check (status in ('present', 'absent', 'camp')),
  marked_by uuid references profiles (id) on delete set null,
  marked_at timestamptz not null default now(),
  primary key (event_id, record_id)
);

alter table attendance_marks enable row level security;
drop policy if exists "admins take attendance" on attendance_marks;
create policy "admins take attendance" on attendance_marks for all
  using (is_unit_admin() and event_id in (select id from calendar_events where unit_id = my_unit_id()))
  with check (is_unit_admin()
              and event_id in (select id from calendar_events where unit_id = my_unit_id())
              and is_unit_cadet_record(record_id));

create or replace function public.touch_attendance_mark() returns trigger
language plpgsql as $$
begin
  new.marked_by := auth.uid();
  new.marked_at := now();
  return new;
end $$;
drop trigger if exists attendance_marks_touch on attendance_marks;
create trigger attendance_marks_touch before insert or update on attendance_marks
  for each row execute function public.touch_attendance_mark();
