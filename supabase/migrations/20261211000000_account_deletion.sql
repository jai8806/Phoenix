-- Phoenix: members can delete their own account (run after the earlier migrations)
--
-- 1. Anything an account created (notices, events, tests, attendance marks…)
--    stays when the account goes: the link to its creator is cleared instead
--    of blocking the delete.
-- 2. delete_my_account(): the signed-in member deletes their own account and
--    profile. Nobody can delete anyone else's account with it.

do $$
declare
  c record;
  col text;
begin
  for c in
    select con.conname, con.conrelid::regclass as tbl, con.conkey, pg_get_constraintdef(con.oid) as def
      from pg_constraint con
     where con.contype = 'f'
       and con.confrelid = 'public.profiles'::regclass
       and con.confdeltype = 'a'          -- "no action": would block deleting a profile
  loop
    select attname into col from pg_attribute where attrelid = c.tbl and attnum = c.conkey[1];
    execute format('alter table %s alter column %I drop not null', c.tbl, col);
    execute format('alter table %s drop constraint %I', c.tbl, c.conname);
    execute format('alter table %s add constraint %I %s on delete set null', c.tbl, c.conname, c.def);
  end loop;
end $$;

create or replace function public.delete_my_account() returns void
language plpgsql security definer set search_path = public, auth as $$
declare
  me uuid := auth.uid();
begin
  if me is null then
    raise exception 'Sign in first.';
  end if;
  delete from auth.users where id = me;   -- the profile goes with it (on delete cascade)
end $$;
revoke all on function public.delete_my_account() from public;
grant execute on function public.delete_my_account() to authenticated;
