-- Phoenix: 2nd and 3rd years run training sessions (run after the earlier migrations)
--
-- Under the CSUO / SUO, 2nd and 3rd year cadets train the juniors: they start
-- training sessions and take attendance for them. They get nothing else from
-- the Command Center (parades, notices, the roster stay with the seniors).
-- The year comes from the nominal roll when the cadet is linked to it, so a
-- cadet cannot unlock this by editing their own profile.

create or replace function public.can_run_training() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce(is_unit_admin() or exists (
    select 1 from profiles p left join unit_roster r on r.id = p.roster_id
     where p.id = auth.uid()
       and p.unit_id = my_unit_id()
       and coalesce(r.training_year, p.training_year) in (2, 3)), false)
$$;
grant execute on function public.can_run_training() to authenticated;

-- Start and edit training sessions (not delete them, and no other kind of event).
drop policy if exists "trainers start training" on calendar_events;
create policy "trainers start training" on calendar_events for insert
  with check (can_run_training() and unit_id = my_unit_id() and kind = 'training');
drop policy if exists "trainers edit training" on calendar_events;
create policy "trainers edit training" on calendar_events for update
  using (can_run_training() and unit_id = my_unit_id() and kind = 'training')
  with check (can_run_training() and unit_id = my_unit_id() and kind = 'training');

-- Take attendance at training sessions.
drop policy if exists "trainers take training attendance" on attendance_marks;
create policy "trainers take training attendance" on attendance_marks for all
  using (can_run_training()
         and event_id in (select id from calendar_events where unit_id = my_unit_id() and kind = 'training'))
  with check (can_run_training()
              and event_id in (select id from calendar_events where unit_id = my_unit_id() and kind = 'training')
              and is_unit_cadet_record(record_id));
