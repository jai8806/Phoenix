-- Account deletion: a member deletes only their own account; what they made stays.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit A', 'army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-0000000000c1', 'ano@a'), ('00000000-0000-0000-0000-0000000000c2', 'cdt@a');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1';
insert into announcements (unit_id, author_id, title, body) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000c1', 'Parade', 'Sat');
insert into calendar_events (unit_id, title, kind, starts_at, created_by) values ('00000000-0000-0000-0000-0000000000b1', 'Parade', 'parade', now(), '00000000-0000-0000-0000-0000000000c1');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
select delete_my_account();
reset role;
do $$ begin
  if exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000c1') then raise exception 'account not deleted'; end if;
  if exists (select 1 from profiles where id = '00000000-0000-0000-0000-0000000000c1') then raise exception 'profile not deleted'; end if;
  if not exists (select 1 from auth.users where id = '00000000-0000-0000-0000-0000000000c2') then raise exception 'another account was deleted'; end if;
  if (select count(*) from announcements where author_id is null) <> 1 then raise exception 'the notice was lost'; end if;
  if (select count(*) from calendar_events where created_by is null) <> 1 then raise exception 'the event was lost'; end if;
end $$;
select 'account deletion check passed' as result;
rollback;
