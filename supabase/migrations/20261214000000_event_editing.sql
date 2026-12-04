-- Phoenix: editing and deleting events and training sessions (run after the earlier migrations)
--
-- Seniors and the ANO already edit and delete any event. 2nd and 3rd year
-- trainers edit any training session; they delete only sessions they started
-- themselves. Deleting a session deletes its attendance with it.

drop policy if exists "trainers delete own training" on calendar_events;
create policy "trainers delete own training" on calendar_events for delete
  using (can_run_training() and unit_id = my_unit_id() and kind = 'training' and created_by = auth.uid());
