-- Event editing: trainers delete only their own training sessions; seniors delete anything.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 't@x'), ('00000000-0000-0000-0000-0000000000c2', 's@x');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', training_year = 2 where id = '00000000-0000-0000-0000-0000000000c1';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', role = 'senior_cadet' where id = '00000000-0000-0000-0000-0000000000c2';
insert into calendar_events (id, unit_id, title, kind, starts_at, created_by) values
  ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Mine', 'training', now(), '00000000-0000-0000-0000-0000000000c1'),
  ('00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000b1', 'Theirs', 'training', now(), '00000000-0000-0000-0000-0000000000c2'),
  ('00000000-0000-0000-0000-0000000000e3', '00000000-0000-0000-0000-0000000000b1', 'Parade', 'parade', now(), '00000000-0000-0000-0000-0000000000c2');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
update calendar_events set title = 'Theirs edited' where id = '00000000-0000-0000-0000-0000000000e2';
update calendar_events set title = 'Parade edited' where id = '00000000-0000-0000-0000-0000000000e3';
delete from calendar_events where id in ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000e2', '00000000-0000-0000-0000-0000000000e3');
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if exists (select 1 from calendar_events where title = 'Mine') then raise exception 'trainer could not delete own session'; end if;
  if not exists (select 1 from calendar_events where title = 'Theirs edited') then raise exception 'trainer could not edit a session / deleted another''s'; end if;
  if not exists (select 1 from calendar_events where title = 'Parade') then raise exception 'trainer edited or deleted a parade'; end if;
end $$;
delete from calendar_events where id = '00000000-0000-0000-0000-0000000000e3';
do $$ begin
  if exists (select 1 from calendar_events where kind = 'parade') then raise exception 'senior could not delete'; end if;
end $$;
select 'event editing check passed' as result;
rollback;
