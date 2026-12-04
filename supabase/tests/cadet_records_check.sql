-- Needs the cadet data from setup 46 (not in the repo). Checks who can see cadet records.
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','ano@a'),('00000000-0000-0000-0000-000000000002','csuo@a'),('00000000-0000-0000-0000-000000000003','juo@a'),('00000000-0000-0000-0000-000000000004','c@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='ano' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet', appointment='csuo' where id='00000000-0000-0000-0000-000000000002';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet', appointment='juo' where id='00000000-0000-0000-0000-000000000003';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id='00000000-0000-0000-0000-000000000004';
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
\echo '--- cadet (expect 0):'
select count(*) from cadet_records;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
\echo '--- JUO (expect 0, and cannot change: UPDATE 0):'
select count(*) from cadet_records;
update cadet_records set rank='X';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
\echo '--- CSUO (expect 79, can update, updated_by set):'
select count(*) from cadet_records;
update cadet_records set camps_attended = 2 where regt_no = (select min(regt_no) from cadet_records) returning updated_by = auth.uid() as by_me;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
\echo '--- ANO (expect 79):'
select count(*) from cadet_records;
reset role;
