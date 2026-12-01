-- Sign-up roster: cadets pick their own name once; unlinked accounts see no unit data.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'RVCE');
insert into units (id, institution_id, name, wing, join_code) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000a1', 'Unit A', 'army', 'ABCD1234');
insert into auth.users (id, email) values
  ('00000000-0000-0000-0000-0000000000c1', 'ano@a'), ('00000000-0000-0000-0000-0000000000c2', 'old@a'),
  ('00000000-0000-0000-0000-0000000000c3', 'new@a'), ('00000000-0000-0000-0000-0000000000c4', 'other@a');
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1', role = 'ano' where id = '00000000-0000-0000-0000-0000000000c1';
update profiles set unit_id = '00000000-0000-0000-0000-0000000000b1' where id = '00000000-0000-0000-0000-0000000000c2';
insert into announcements (unit_id, author_id, title, body) values ('00000000-0000-0000-0000-0000000000b1', '00000000-0000-0000-0000-0000000000c1', 'Parade', 'Sat');
insert into unit_roster (id, unit_id, full_name, division, training_year, rank, appointment) values
  ('00000000-0000-0000-0000-0000000000d1', '00000000-0000-0000-0000-0000000000b1', 'Test Suo', 'sd', 3, 'SUO', 'suo'),
  ('00000000-0000-0000-0000-0000000000d2', '00000000-0000-0000-0000-0000000000b1', 'Test Third', 'sw', 3, null, null),
  ('00000000-0000-0000-0000-0000000000d3', '00000000-0000-0000-0000-0000000000b1', 'Test First', 'sd', 1, null, null);
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;

-- The ANO is never asked and still sees everything.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c1';
do $$ begin
  if roster_needed() then raise exception 'ANO asked to pick'; end if;
  if (select count(*) from announcements) <> 1 then raise exception 'ANO lost access'; end if;
end $$;

-- An older member must pick, and meanwhile sees no unit data.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
do $$ begin
  if not roster_needed() then raise exception 'old member not asked to pick'; end if;
  if (select count(*) from announcements) <> 0 then raise exception 'unlinked member sees notices'; end if;
  if (select count(*) from roster_choices(null)) <> 3 then raise exception 'choices wrong'; end if;
end $$;
select claim_roster(null, '00000000-0000-0000-0000-0000000000d1');
do $$ begin
  if roster_needed() then raise exception 'still asked after picking'; end if;
  if (select count(*) from announcements) <> 1 then raise exception 'linked member cannot see notices'; end if;
  if not exists (select 1 from profiles where id = auth.uid() and full_name = 'Test Suo' and rank = 'SUO'
                 and appointment = 'suo' and role = 'senior_cadet' and training_year = 3 and division = 'sd')
    then raise exception 'profile not filled from the roll'; end if;
end $$;
-- Cannot pick twice or change own link.
do $$ begin
  begin perform claim_roster(null, '00000000-0000-0000-0000-0000000000d2'); raise exception 'picked twice';
  exception when raise_exception then if sqlerrm = 'picked twice' then raise; end if; end;
end $$;
do $$ begin
  begin update profiles set roster_id = null where id = auth.uid(); raise exception 'self-unlink allowed';
  exception when insufficient_privilege then null; end;
end $$;

-- A new account joins with the code: the plain join is refused, a taken name is refused.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c3';
do $$ begin
  begin perform join_unit('ABCD1234'); raise exception 'plain join allowed';
  exception when raise_exception then if sqlerrm = 'plain join allowed' then raise; end if; end;
  if (select count(*) from roster_choices('abcd1234')) <> 2 then raise exception 'taken name still offered'; end if;
  begin perform claim_roster('ABCD1234', '00000000-0000-0000-0000-0000000000d1'); raise exception 'took a taken name';
  exception when raise_exception then if sqlerrm = 'took a taken name' then raise; end if; end;
  begin perform roster_choices('WRONG'); raise exception 'wrong code accepted';
  exception when raise_exception then if sqlerrm = 'wrong code accepted' then raise; end if; end;
end $$;
select claim_roster('ABCD1234', '00000000-0000-0000-0000-0000000000d2', 'sgt');
do $$ begin
  if not exists (select 1 from profiles where id = auth.uid() and unit_id = '00000000-0000-0000-0000-0000000000b1'
                 and rank = 'SGT' and role = 'cadet' and appointment is null and full_name = 'Test Third')
    then raise exception 'new cadet not set up'; end if;
end $$;

-- A first year gets no rank even if one is sent.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c4';
select claim_roster('ABCD1234', '00000000-0000-0000-0000-0000000000d3', 'SGT');
do $$ begin
  if exists (select 1 from profiles where id = auth.uid() and rank is not null) then raise exception 'first year got a rank'; end if;
end $$;

-- The SUO unlinks a wrong pick and adds a missing name.
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c2';
update profiles set roster_id = null where id = '00000000-0000-0000-0000-0000000000c4';
insert into unit_roster (unit_id, full_name, division, training_year) values ('00000000-0000-0000-0000-0000000000b1', 'Late Joiner', 'sd', 1);
set local request.jwt.claim.sub = '00000000-0000-0000-0000-0000000000c4';
do $$ begin
  if not roster_needed() then raise exception 'unlink did not work'; end if;
  if (select count(*) from roster_choices(null)) <> 2 then raise exception 'freed or added name missing'; end if;
end $$;
reset role;
do $$ begin
  if (select roster_id from profiles where id = '00000000-0000-0000-0000-0000000000c2') is null then raise exception 'self-unlink was allowed'; end if;
end $$;
select 'sign-up roster check passed' as result;
rollback;
