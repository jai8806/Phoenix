-- Voiding and re-marking: a corrected key and a voided question change every score; cadets can't re-mark.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','suo@a'), ('00000000-0000-0000-0000-000000000002','c@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id='00000000-0000-0000-0000-000000000002';
insert into questions (id, unit_id, subject, prompt, options, correct_index, status) values
 ('00000000-0000-0000-0000-00000000c001', null, 'Drill', 'Q1?', array['a','b','c','d'], 0, 'approved'),
 ('00000000-0000-0000-0000-00000000c002', null, 'Drill', 'Q2?', array['a','b','c','d'], 1, 'approved'),
 ('00000000-0000-0000-0000-00000000c003', null, 'Drill', 'Q3?', array['a','b','c','d'], 2, 'approved');
insert into tests (id, unit_id, title, duration_minutes, marks_correct, marks_wrong, created_by)
values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Mock', 10, 2, 0.5, '00000000-0000-0000-0000-000000000001');
insert into test_questions (test_id, question_id, position) values
 ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c001',1),
 ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c002',2),
 ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c003',3);
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated;
grant all on all sequences in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
-- The cadet answers 3, 3, 2 (option index): Q1 wrong, Q2 wrong, Q3 right -> -0.5 -0.5 +2 = 1.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select submit_attempt(tid => '00000000-0000-0000-0000-0000000000e1', answers => '{"00000000-0000-0000-0000-00000000c001": 3, "00000000-0000-0000-0000-00000000c002": 3, "00000000-0000-0000-0000-00000000c003": 2}'::jsonb);
do $$ begin
  begin perform remark_test('00000000-0000-0000-0000-0000000000e1'); raise exception 'cadet re-marked';
  exception when raise_exception then if sqlerrm = 'cadet re-marked' then raise; end if; end;
end $$;
reset role;
-- The key of Q1 was wrong (should be 3) and Q2 is voided.
update questions set correct_index = 3 where id = '00000000-0000-0000-0000-00000000c001';
insert into test_void_questions (test_id, question_id, reason) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c002','unanswerable');
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select remark_test('00000000-0000-0000-0000-0000000000e1');
reset role;
do $$ begin
  -- Q1 right now (+2), Q2 void (+2), Q3 right (+2) = 6.
  if (select score from test_attempts) <> 6 then raise exception 'remark gave %', (select score from test_attempts); end if;
end $$;
select 'void and remark check passed' as result;
rollback;
