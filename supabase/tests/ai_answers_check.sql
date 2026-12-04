-- Plays through AI answers: live straight away, unsure ones first in the check queue, corrections make unit copies.
-- Run after 00_auth_stub.sql and all migrations.
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000002','csuo@a'), ('00000000-0000-0000-0000-000000000004','c@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet', appointment='csuo' where id='00000000-0000-0000-0000-000000000002';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id='00000000-0000-0000-0000-000000000004';
insert into questions (id, unit_id, subject, prompt, options, correct_index, explanation, status) values
 ('00000000-0000-0000-0000-0000000000f1', null, 'Book', 'How many directorates?', array['15','16','17','18'], null, 'NCC I · Q2', 'draft'),
 ('00000000-0000-0000-0000-0000000000f2', null, 'Book', 'Highest war award?', array['VrC','PVC','KC','SM'], null, 'AF III · Q4', 'draft');
-- the setup update, as file 45 does it
update questions as q set correct_index = v.ci, status = 'approved', answer_checked = false, answer_note = v.note
  from (values ('00000000-0000-0000-0000-0000000000f1', 0, 'AI · models disagree, please check'), ('00000000-0000-0000-0000-0000000000f2', 1, 'AI · models agree')) as v(id, ci, note)
 where q.id = v.id::uuid and q.unit_id is null and q.correct_index is null;
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated;
grant all on all sequences in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
\echo '--- cadet practises with both straight away (expect 2):'
select count(*) from questions where status = 'approved';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
\echo '--- check queue: unsure one first (expect directorates, then award):'
select prompt, correct_index, answer_note from review_queue(10);
\echo '--- CSUO corrects the directorates answer and wording; confirms the award:'
select adopt_question('00000000-0000-0000-0000-0000000000f1', 2::smallint, null, 'How many NCC directorates are there?') is not null;
select adopt_question('00000000-0000-0000-0000-0000000000f2', 1::smallint) is not null;
select prompt, correct_index, answer_checked, adopted_from is not null as copy from questions where unit_id is not null order by prompt;
\echo '--- queue now empty (expect 0):'
select count(*) from review_queue(10);
\echo '--- correcting the unit copy again edits it in place (expect still 2 unit rows):'
select adopt_question((select id from questions where unit_id is not null and prompt like 'How many NCC%'), 2::smallint, null, null, array['15','16','17','19']);
select count(*) from questions where unit_id is not null;
\echo '--- duplicate options refused:'
select adopt_question('00000000-0000-0000-0000-0000000000f2', 1::smallint, null, null, array['A','A','B','C']);
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
\echo '--- a cadet cannot (expect error):'
select adopt_question('00000000-0000-0000-0000-0000000000f2', 0::smallint);
reset role;
