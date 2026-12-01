-- Phoenix: cadets sign up by picking their name from the unit's nominal roll
-- (run after the earlier migrations)
--
-- The CSUO / SUO loads the unit's nominal roll (names, SD / SW, year, and the
-- rank or appointment of the senior cadets) into unit_roster. A new account
-- enters the unit code and then picks its own name. Picking a name links the
-- account to it, fills in the name, year, SD / SW and rank, and makes the
-- appointment holders senior cadets. Each name can be picked once.
--
-- Once a unit has a nominal roll, only accounts linked to a name (and the
-- ANO) can see the unit's data. Accounts that joined earlier pick their name
-- the next time they open the app. The CSUO / SUO can unlink a wrongly picked
-- name and add names that are missing.

create table if not exists unit_roster (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references units (id) on delete cascade,
  full_name text not null,
  division division,
  training_year smallint check (training_year between 1 and 3),
  rank text,
  appointment text check (appointment is null or appointment in ('csuo', 'suo', 'juo', 'csm', 'cqms')),
  created_at timestamptz not null default now(),
  unique (unit_id, full_name)
);
create index if not exists unit_roster_unit_idx on unit_roster (unit_id);

alter table profiles add column if not exists roster_id uuid unique references unit_roster (id) on delete set null;

create or replace function public.my_roster_id() returns uuid
language sql stable security definer set search_path = public as $$
  select roster_id from profiles where id = auth.uid()
$$;

-- A unit member who hasn't picked their name (in a unit that has a nominal
-- roll) belongs to no unit as far as the unit's data is concerned.
create or replace function public.my_unit_id() returns uuid
language sql stable security definer set search_path = public as $$
  select p.unit_id from profiles p
   where p.id = auth.uid()
     and (p.roster_id is not null or p.role = 'ano'
          or not exists (select 1 from unit_roster r where r.unit_id = p.unit_id))
$$;

alter table unit_roster enable row level security;
drop policy if exists "unit reads roster" on unit_roster;
create policy "unit reads roster" on unit_roster for select using (unit_id = my_unit_id());
drop policy if exists "command manages roster" on unit_roster;
create policy "command manages roster" on unit_roster for all
  using (is_unit_command() and unit_id = my_unit_id())
  with check (is_unit_command() and unit_id = my_unit_id());

-- Nobody links or unlinks their own name except through claim_roster.
drop policy if exists "edit self" on profiles;
create policy "edit self" on profiles for update using (id = auth.uid())
  with check (id = auth.uid() and role = my_role()
              and appointment is not distinct from my_appointment()
              and unit_id is not distinct from my_unit_id()
              and roster_id is not distinct from my_roster_id());

-- Does the signed-in account still need to pick its name?
create or replace function public.roster_needed() returns boolean
language sql stable security definer set search_path = public as $$
  select coalesce((
    select p.roster_id is null and p.role <> 'ano' and p.unit_id is not null
           and exists (select 1 from unit_roster r where r.unit_id = p.unit_id)
      from profiles p where p.id = auth.uid()), false)
$$;

-- Names not picked yet. [code]: the unit code; empty for an account already in the unit.
create or replace function public.roster_choices(code text default null)
returns table (id uuid, full_name text, division division, training_year smallint, rank text, appointment text)
language plpgsql stable security definer set search_path = public as $$
declare target uuid;
begin
  if auth.uid() is null then raise exception 'Sign in first.'; end if;
  if code is null or trim(code) = '' then
    select p.unit_id into target from profiles p where p.id = auth.uid();
  else
    select u.id into target from units u where u.join_code = upper(trim(code));
  end if;
  if target is null then raise exception 'Unknown unit code'; end if;
  return query
    select r.id, r.full_name, r.division, r.training_year, r.rank, r.appointment
      from unit_roster r
     where r.unit_id = target
       and not exists (select 1 from profiles x where x.roster_id = r.id)
     order by r.training_year desc nulls last, r.full_name;
end $$;

-- Link the signed-in account to a name. [chosen_rank]: a 3rd year whose
-- name has no rank picks CDT, LCPL, CPL or SGT.
create or replace function public.claim_roster(code text, entry uuid, chosen_rank text default null)
returns void
language plpgsql security definer set search_path = public as $$
declare
  me uuid := auth.uid();
  target uuid;
  p profiles;
  r unit_roster;
  new_rank text;
begin
  if me is null then raise exception 'Sign in first.'; end if;
  select * into p from profiles where profiles.id = me;
  if not found then raise exception 'Your profile is missing.'; end if;
  if p.role = 'ano' then raise exception 'The ANO does not pick a name.'; end if;
  if p.roster_id is not null then raise exception 'You have already picked your name.'; end if;
  if code is null or trim(code) = '' then
    target := p.unit_id;
  else
    select u.id into target from units u where u.join_code = upper(trim(code));
  end if;
  if target is null then raise exception 'Unknown unit code'; end if;
  if p.unit_id is not null and p.unit_id <> target then
    raise exception 'You already belong to a unit. Ask your CSUO / SUO if you need to move.';
  end if;
  select * into r from unit_roster where unit_roster.id = entry and unit_roster.unit_id = target for update;
  if not found then raise exception 'That name is not on this unit''s nominal roll.'; end if;
  if exists (select 1 from profiles x where x.roster_id = entry) then
    raise exception 'Someone has already picked that name. Tell your CSUO / SUO.';
  end if;

  new_rank := r.rank;
  if new_rank is null and r.training_year = 3 and upper(coalesce(chosen_rank, '')) in ('CDT', 'LCPL', 'CPL', 'SGT') then
    new_rank := upper(chosen_rank);
  end if;

  update profiles set
    unit_id = target,
    roster_id = r.id,
    full_name = r.full_name,
    division = coalesce(r.division, p.division),
    training_year = coalesce(r.training_year, p.training_year),
    rank = new_rank,
    role = case when r.appointment is not null then 'senior_cadet'::app_role else p.role end,
    appointment = case when r.appointment is not null then r.appointment
                       when p.role = 'senior_cadet' then p.appointment end
  where profiles.id = me;
end $$;

-- Joining with the code alone only works for units without a nominal roll.
create or replace function public.join_unit(code text) returns uuid
language plpgsql security definer set search_path = public as $$
declare target uuid;
begin
  select id into target from units where join_code = upper(trim(code));
  if target is null then raise exception 'Unknown unit code'; end if;
  if exists (select 1 from unit_roster r where r.unit_id = target) then
    raise exception 'Pick your name from the nominal roll. Update Phoenix to the newest version first.';
  end if;
  update profiles set unit_id = target, role = 'cadet'
    where id = auth.uid() and unit_id is null;
  if not found then raise exception 'You already belong to a unit. Ask your ANO to move you.'; end if;
  return target;
end $$;

grant execute on function public.roster_needed() to authenticated;
grant execute on function public.roster_choices(text) to authenticated;
grant execute on function public.claim_roster(text, uuid, text) to authenticated;
revoke execute on function public.roster_choices(text) from anon;
revoke execute on function public.claim_roster(text, uuid, text) from anon;
