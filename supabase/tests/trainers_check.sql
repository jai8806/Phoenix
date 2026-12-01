-- Trainers: 2nd and 3rd years start training sessions and take their attendance, nothing more.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'y2@x'), ('00000000-0000-0000-0000-0000000000c2', 'y1@x');
insert into unit_roster (id, unit_id, full_name, division, training_year) values
  ('00000000-0000-0000-0000-0000000000f1', '00000000-0000-0000-0000-0000000000b1', 'Second Year', 'sd', 2),
  ('00000000-0000-0000-0000-0000000000f2', '00000000-0000-0000-0000-0000000000b1', 'First Year', 'sd', 1);
-- The 1st year claims to be a 3rd year on their profile; the roll says 1st.
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', roster_id = '00000000-0000-0000-0000-0000000000f1', training_year = 2 where id = '00000000-0000-0000-0000-0000000000c1';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', roster_id = '00000000-0000-0000-0000-0000000000f2', training_year = 3 where id = '00000000-0000-0000-0000-0000000000c2';
insert into cadet_records (id, unit_id, regt_no, enrol_year, wing, name) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'KA26SDA000001', 2026, 'SD', 'JUNIOR ONE');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into calendar_events (id, unit_id, title, kind, starts_at, training_type, for_years) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Drill', 'training', now(), 'Drill', '{1}');
insert into attendance_marks (event_id, record_id, status) values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d1', 'present');
update attendance_marks set status = 'excused' where event_id = '00000000-0000-0000-0000-0000000000e1';
do $$ begin
  if (select status from attendance_marks) <> 'excused' then raise exception 'trainer could not mark'; end if;
  begin
    insert into calendar_events (unit_id, title, kind, starts_at) values ('00000000-0000-0000-0000-0000000000b1', 'Parade', 'parade', now());
    raise exception 'trainer made a parade';
  exception when insufficient_privilege then null; end;
  delete from calendar_events where id = '00000000-0000-0000-0000-0000000000e1';
  if not exists (select 1 from calendar_events) then raise exception 'trainer deleted a session'; end if;
end $$;

set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if can_run_training() then raise exception '1st year can run training'; end if;
  begin
    insert into calendar_events (unit_id, title, kind, starts_at) values ('00000000-0000-0000-0000-0000000000b1', 'x', 'training', now());
    raise exception '1st year started a session';
  exception when insufficient_privilege then null; end;
  update attendance_marks set status = 'absent';
end $$;
reset role;
do $$ begin
  if (select status from attendance_marks) <> 'excused' then raise exception '1st year changed a mark'; end if;
end $$;
select 'trainers check passed' as result;
rollback;
