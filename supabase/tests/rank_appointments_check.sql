-- Checks that rank sets appointment, and that nobody promotes themselves. Run after 00_auth_stub.sql and the migrations up to 20261204.
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','ano@a'),('00000000-0000-0000-0000-000000000002','jai@a'),('00000000-0000-0000-0000-000000000004','c@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='ano', rank='Lt' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', rank='SUO' where id='00000000-0000-0000-0000-000000000002';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', rank='CDT' where id='00000000-0000-0000-0000-000000000004';
\echo '--- before (like the live data): SUO is a cadet'
select full_name, role, rank, appointment from profiles order by full_name;
\i /var/tmp/phx-pg/20261205000000_rank_appointments.sql
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
\echo '--- the SUO now has full command (expect t):'
select is_unit_command();
\echo '--- the SUO makes the cadet CSM by rank (expect senior_cadet / csm):'
update profiles set rank = 'CSM' where id = '00000000-0000-0000-0000-000000000004';
select role, appointment from profiles where id = '00000000-0000-0000-0000-000000000004';
\echo '--- and back to CPL (expect appointment cleared):'
update profiles set rank = 'CPL' where id = '00000000-0000-0000-0000-000000000004';
select role, appointment from profiles where id = '00000000-0000-0000-0000-000000000004';
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
update profiles set role='cadet' where id = '00000000-0000-0000-0000-000000000004';
\echo '--- a cadet cannot promote themselves by rank (expect RLS error):'
reset role;
update profiles set role='cadet', appointment=null where id = '00000000-0000-0000-0000-000000000004';
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
update profiles set rank = 'CSUO' where id = auth.uid();
reset role;
select role, rank, appointment from profiles where id = '00000000-0000-0000-0000-000000000004';
