-- Re-scan: only seniors allow it; the attempt goes and the cadet can submit again after the close.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','suo@a'), ('00000000-0000-0000-0000-000000000002','c@a'), ('00000000-0000-0000-0000-000000000003','d@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id in ('00000000-0000-0000-0000-000000000002','00000000-0000-0000-0000-000000000003');
insert into questions (id, unit_id, subject, prompt, options, correct_index, status) values
 ('00000000-0000-0000-0000-00000000c001', '00000000-0000-0000-0000-0000000000b1', 'Drill', 'Q1?', array['a','b','c','d'], 1, 'approved');
-- An OMR mock that closed ten minutes ago.
insert into tests (id, unit_id, title, duration_minutes, marks_correct, marks_wrong, created_by, mode, started_at, closes_at)
values ('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-0000000000b1', 'Mock', 10, 2, 0.5, '00000000-0000-0000-0000-000000000001',
        'omr', now() - interval '1 hour', now() - interval '10 minutes');
insert into test_questions (test_id, question_id, position) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-00000000c001',1);
insert into test_attempts (test_id, cadet_id, submitted_at, score) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-000000000002', now() - interval '30 minutes', -0.5);
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated;
grant all on all sequences in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;

-- A cadet can't allow their own re-scan.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  begin perform allow_rescan('00000000-0000-0000-0000-0000000000e1', auth.uid()); raise exception 'cadet allowed own rescan';
  exception when raise_exception then if sqlerrm = 'cadet allowed own rescan' then raise; end if; end;
end $$;

-- The SUO allows it: the old attempt goes.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select allow_rescan('00000000-0000-0000-0000-0000000000e1', '00000000-0000-0000-0000-000000000002');
reset role;
do $$ begin
  if exists (select 1 from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') then raise exception 'old attempt kept'; end if;
end $$;
set local role authenticated;

-- The cadet submits again although the mock has closed; another cadet still can't.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
select submit_attempt(tid => '00000000-0000-0000-0000-0000000000e1', answers => '{"00000000-0000-0000-0000-00000000c001": 1}'::jsonb);
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
do $$ begin
  begin perform submit_attempt(tid => '00000000-0000-0000-0000-0000000000e1', answers => '{}'::jsonb); raise exception 'closed mock accepted';
  exception when raise_exception then if sqlerrm = 'closed mock accepted' then raise; end if; end;
end $$;
reset role;
do $$ begin
  if (select score from test_attempts where cadet_id = '00000000-0000-0000-0000-000000000002') <> 2 then raise exception 'rescan not marked'; end if;
end $$;
select 'omr rescan check passed' as result;
rollback;
