-- Paperwork for all: any unit member reads cadet records; only command edits; other units see nothing.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit A', 'army'),
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'Unit B', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'cdt@a'), ('00000000-0000-0000-0000-0000000000c9', 'x@b');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1' where id = '00000000-0000-0000-0000-0000000000c1';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b2' where id = '00000000-0000-0000-0000-0000000000c9';
insert into cadet_records (id, unit_id, regt_no, enrol_year, wing, name, aadhaar) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'KA2026SDIA0000001', 2026, 'SD', 'TEST CADET', '999900001111');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
do $$ begin
  if (select count(*) from cadet_records) <> 1 then raise exception 'a cadet cannot read the unit records'; end if;
  if (select count(*) from unit_cadet_list()) <> 1 then raise exception 'a cadet cannot read the cadet list'; end if;
end $$;
update cadet_records set name = 'CHANGED';
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c9';
do $$ begin
  if exists (select 1 from cadet_records) or exists (select 1 from unit_cadet_list()) then raise exception 'another unit can read the records'; end if;
end $$;
reset role;
do $$ begin
  if (select name from cadet_records) <> 'TEST CADET' then raise exception 'a cadet changed a record'; end if;
end $$;
select 'paperwork for all check passed' as result;
rollback;
