-- Training sessions: kinds, years, excused marks and a cadet's own attendance.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Test unit', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'suo@x'), ('00000000-0000-0000-0000-0000000000c2', 'cdt@x'), ('00000000-0000-0000-0000-0000000000c3', 'cdt2@x');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', rank = 'SUO' where id = '00000000-0000-0000-0000-0000000000c1';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', regimental_no = 'KA21SDA111111' where id = '00000000-0000-0000-0000-0000000000c2';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', regimental_no = 'KA21SDA222222' where id = '00000000-0000-0000-0000-0000000000c3';
insert into cadet_records (id, unit_id, regt_no, enrol_year, wing, name) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'KA21 SDA 111111', 2025, 'SD', 'CADET ONE'),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000b1', 'KA21SDA222222', 2024, 'SW', 'CADET TWO');
insert into calendar_events (id, unit_id, title, kind, starts_at, training_type, for_years) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'IDSSC training', 'training', now(), 'IDSSC training', '{2}');

-- A bad year list is refused.
do $$ begin
  begin
    insert into calendar_events (unit_id, title, kind, starts_at, for_years) values ('00000000-0000-0000-0000-0000000000b1', 'x', 'training', now(), '{4}');
    raise exception 'year 4 was accepted';
  exception when check_violation then null; end;
end $$;

-- The SUO marks one present, one excused.
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into attendance_marks (event_id, record_id, status) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d1', 'present'),
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000d2', 'excused');

-- Each cadet sees only their own mark (regimental number matched without spaces).
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if (select count(*) from my_attendance()) <> 1 or (select status from my_attendance()) <> 'present' then
    raise exception 'cadet one should see exactly their present mark';
  end if;
  if exists (select 1 from attendance_marks) then raise exception 'a cadet can read attendance_marks directly'; end if;
end $$;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
do $$ begin
  if (select status from my_attendance()) <> 'excused' then raise exception 'cadet two should see excused'; end if;
end $$;
reset role;
select 'training sessions check passed' as result;
rollback;
