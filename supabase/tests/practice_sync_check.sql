-- Practice answers: each cadet sees and changes only their own.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Test unit', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'a@x'), ('00000000-0000-0000-0000-0000000000c2', 'b@x');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1';
insert into questions (id, unit_id, subject, prompt, options, correct_index, status) values
  ('00000000-0000-0000-0000-0000000000f1', null, 'Map Reading', 'Q', array['a','b'], 0, 'approved');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into practice_answers (question_id, correct) values ('00000000-0000-0000-0000-0000000000f1', false);
insert into practice_answers (question_id, correct, answered_at) values ('00000000-0000-0000-0000-0000000000f1', true, now() + interval '1 minute')
  on conflict (cadet_id, question_id) do update set correct = excluded.correct, answered_at = excluded.answered_at;
do $$ begin
  if (select correct from practice_answers) is not true then raise exception 'upsert did not update'; end if;
end $$;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if exists (select 1 from practice_answers) then raise exception 'another cadet can read the answers'; end if;
  begin
    insert into practice_answers (cadet_id, question_id, correct) values ('00000000-0000-0000-0000-0000000000c1', '00000000-0000-0000-0000-0000000000f1', false);
    raise exception 'wrote another cadet''s answer';
  exception when insufficient_privilege then null; end;
end $$;
delete from practice_answers;  -- removes nothing of cadet one's
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
do $$ begin
  if (select count(*) from practice_answers) <> 1 then raise exception 'cadet one lost their answer'; end if;
end $$;
reset role;
select 'practice sync check passed' as result;
rollback;
