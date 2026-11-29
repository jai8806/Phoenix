insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army'),('00000000-0000-0000-0000-0000000000b2','00000000-0000-0000-0000-0000000000a1','Unit B','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000003','csm@a'),('00000000-0000-0000-0000-000000000004','c@a'),('00000000-0000-0000-0000-000000000005','juo@b');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet', appointment='csm' where id='00000000-0000-0000-0000-000000000003';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id='00000000-0000-0000-0000-000000000004';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b2', role='senior_cadet', appointment='juo' where id='00000000-0000-0000-0000-000000000005';
insert into cadet_records (id, unit_id, regt_no, enrol_year, wing, name, aadhaar) values
 ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000b1','KA2026SDIA0000001',2026,'SD','CADET ONE','999900001111'),
 ('00000000-0000-0000-0000-0000000000c2','00000000-0000-0000-0000-0000000000b1','KA2025SWIA0000002',2025,'SW','CADET TWO',null),
 ('00000000-0000-0000-0000-0000000000c9','00000000-0000-0000-0000-0000000000b2','KA2024SDIA0000009',2024,'SD','OTHER UNIT',null);
insert into calendar_events (id, unit_id, title, kind, starts_at) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000b1','Parade 12','parade', now());
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set role authenticated;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000003';
\echo '--- CSM sees the cadet list (expect 2, no Aadhaar column) but not the records (expect 0):'
select regt_no, name, wing, enrol_year from unit_cadet_list();
select count(*) from cadet_records;
\echo '--- CSM marks attendance (expect INSERT 0 2), then changes one to camp:'
insert into attendance_marks (event_id, record_id, status) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c1','present'),('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c2','absent');
insert into attendance_marks (event_id, record_id, status) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c2','camp') on conflict (event_id, record_id) do update set status = excluded.status;
select status, marked_by = auth.uid() as by_me from attendance_marks order by status;
\echo '--- another unit''s cadet is refused (expect RLS error):'
insert into attendance_marks (event_id, record_id, status) values ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000c9','present');
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000004';
\echo '--- a cadet sees nothing (expect 0, 0):'
select count(*) from unit_cadet_list();
select count(*) from attendance_marks;
set request.jwt.claim.sub = '00000000-0000-0000-0000-000000000005';
\echo '--- a JUO of another unit sees nothing here (expect 1 = own unit only, 0 marks):'
select count(*) from unit_cadet_list();
select count(*) from attendance_marks;
reset role;
