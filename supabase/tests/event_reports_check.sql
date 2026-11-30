-- Event reports: shared in the unit, edited by the author or seniors; unit files by unit folder.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values
  ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit A', 'army'),
  ('00000000-0000-0000-0000-0000000000b2', '00000000-0000-0000-0000-0000000000a1', 'Unit B', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'cdt@a'), ('00000000-0000-0000-0000-0000000000c2', 'cdt2@a'),
  ('00000000-0000-0000-0000-0000000000c3', 'suo@a'), ('00000000-0000-0000-0000-0000000000c9', 'x@b');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1' where id in ('00000000-0000-0000-0000-0000000000c1','00000000-0000-0000-0000-0000000000c2','00000000-0000-0000-0000-0000000000c3');
update profiles set rank = 'SUO' where id = '00000000-0000-0000-0000-0000000000c3';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b2' where id = '00000000-0000-0000-0000-0000000000c9';
grant usage on schema public, auth, storage to authenticated; grant all on all tables in schema public, storage to authenticated; grant execute on all functions in schema public, auth, storage to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
insert into event_reports (id, title) values ('00000000-0000-0000-0000-0000000000e1', 'Ekta Diwas');
insert into storage.objects (bucket_id, name) values ('unit-files', '00000000-0000-0000-0000-0000000000b1/reports/e1/a.jpg');
do $$ begin
  begin
    insert into storage.objects (bucket_id, name) values ('unit-files', '00000000-0000-0000-0000-0000000000b1/letterhead/header.jpg');
    raise exception 'a cadet replaced the letterhead';
  exception when insufficient_privilege then null; end;
end $$;
-- another cadet of the unit sees it but cannot change it
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if (select count(*) from event_reports) <> 1 then raise exception 'unit member cannot see the report'; end if;
end $$;
update event_reports set title = 'hacked';
-- the SUO can edit it and set the letterhead
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
update event_reports set title = 'Rashtriya Ekta Diwas';
insert into storage.objects (bucket_id, name) values ('unit-files', '00000000-0000-0000-0000-0000000000b1/letterhead/header.jpg');
-- another unit sees nothing
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c9';
do $$ begin
  if exists (select 1 from event_reports) or exists (select 1 from storage.objects where bucket_id = 'unit-files') then
    raise exception 'another unit can see the reports or files';
  end if;
end $$;
reset role;
do $$ begin
  if (select title from event_reports) <> 'Rashtriya Ekta Diwas' then raise exception 'wrong title: other cadet edited, or SUO could not'; end if;
end $$;
select 'event reports check passed' as result;
rollback;
