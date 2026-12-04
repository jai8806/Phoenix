-- Secure exams: the attempt keeps how often the phone left the app and went online.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','ano@a'), ('00000000-0000-0000-0000-000000000002','c@a'), ('00000000-0000-0000-0000-000000000003','d@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='ano' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id in ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
insert into questions (id, unit_id, subject, prompt, options, correct_index, status) values
 ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000b1', 'Drill', 'Q1?', array['a','b','c','d'], 1, 'approved');
insert into tests (id, unit_id, title, duration_minutes, marks_correct, marks_wrong, created_by)
values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Mock', 10, 2, 0.5, '00000000-0000-0000-0000-000000000001');
insert into test_questions (test_id, question_id, position) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c001',1);
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated;
grant all on all sequences in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;

-- A new phone sends both counts.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select submit_attempt(tid => '00000000-0000-0000-0000-0000000000e1', answers => '{"00000000-0000-0000-0000-00000000c001": 1}'::jsonb,
                      focus_lost => 1, went_online => 2, away_seconds => 95);
-- An old phone (no went_online) still submits.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
select submit_attempt(tid => '00000000-0000-0000-0000-0000000000e1', answers => '{}'::jsonb, focus_lost => 0);
reset role;
do $$ begin
  if (select went_online_count from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') <> 2 then
    raise exception 'went online not kept'; end if;
  if (select away_seconds from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') <> 95 then
    raise exception 'time away not kept'; end if;
  if (select focus_lost_count from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') <> 1 then
    raise exception 'left app not kept'; end if;
  if (select score from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') <> 2 then
    raise exception 'not marked'; end if;
  if (select went_online_count from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000003') <> 0 then
    raise exception 'old phone count wrong'; end if;
end $$;
select 'secure exams check passed' as result;
rollback;
