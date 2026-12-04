-- Phoenix: training sessions and attendance monitoring (run after the earlier migrations)
--
-- A training session is a calendar event of kind 'training' with a type
-- (Strength training, IDSSC, RDC, TSC, Drill...) and the NCC years it is for
-- (null = all years). Attendance uses the same marks as the parade state, plus
-- 'excused' (absent with permission, not counted against the cadet).

alter table calendar_events drop constraint if exists calendar_events_kind_check;
alter table calendar_events add constraint calendar_events_kind_check
  check (kind in ('parade', 'camp', 'exam', 'test', 'event', 'training'));
alter table calendar_events add column if not exists training_type text;
alter table calendar_events add column if not exists for_years smallint[];  -- {1,2,3}; null = everyone
alter table calendar_events drop constraint if exists calendar_events_for_years_check;
alter table calendar_events add constraint calendar_events_for_years_check
  check (for_years is null or (for_years <@ array[1, 2, 3]::smallint[] and cardinality(for_years) > 0));

alter table attendance_marks drop constraint if exists attendance_marks_status_check;
alter table attendance_marks add constraint attendance_marks_status_check
  check (status in ('present', 'absent', 'camp', 'excused'));

-- A cadet's own attendance: every parade, training session and event that took
-- attendance and was meant for their year, with their mark. The cadet's app
-- account is matched to their cadet record by regimental number. Nobody else's
-- marks are returned.
create or replace function public.my_attendance()
returns table (event_id uuid, title text, kind text, training_type text, starts_at timestamptz, status text)
language sql stable security definer set search_path = public as $$
  with me as (
    select r.id, r.enrol_year
      from cadet_records r
      join profiles p on p.id = auth.uid()
     where r.unit_id = p.unit_id
       and upper(replace(r.regt_no, ' ', '')) = upper(replace(coalesce(p.regimental_no, ''), ' ', ''))
     limit 1
  )
  select e.id, e.title, e.kind, e.training_type, e.starts_at, m.status
    from me
    join attendance_marks m on m.record_id = me.id
    join calendar_events e on e.id = m.event_id
   order by e.starts_at desc
$$;
grant execute on function public.my_attendance() to authenticated;
