-- Phoenix: a cadet's rank sets their appointment (run after the earlier migrations)
--
-- Rank and appointment used to be set separately, so an SUO could still be a
-- "cadet" in the app and get no access. Now a rank of CSUO, SUO, JUO, CSM or
-- CQMS makes the member a senior cadet with that appointment, and a lower rank
-- clears the appointment. (Nobody can change their own rank to promote
-- themselves: the "edit self" policy still refuses any change of role.)

create or replace function public.sync_appointment_from_rank() returns trigger
language plpgsql as $$
declare
  r text := upper(coalesce(trim(new.rank), ''));
begin
  if new.role = 'ano' then
    new.appointment := null;
    return new;
  end if;
  if tg_op = 'INSERT' or new.rank is distinct from old.rank then
    if r in ('CSUO', 'SUO', 'JUO', 'CSM', 'CQMS') then
      new.role := 'senior_cadet';
      new.appointment := lower(r);
    elsif tg_op = 'UPDATE' and old.appointment is not null and new.appointment is not distinct from old.appointment then
      new.appointment := null;
    end if;
  end if;
  return new;
end $$;

drop trigger if exists profiles_rank_appointment on profiles;
create trigger profiles_rank_appointment before insert or update on profiles
  for each row execute function public.sync_appointment_from_rank();

-- Fix members whose rank already says CSUO / SUO / JUO / CSM / CQMS.
update profiles
   set role = 'senior_cadet', appointment = lower(upper(trim(rank)))
 where role <> 'ano'
   and upper(trim(rank)) in ('CSUO', 'SUO', 'JUO', 'CSM', 'CQMS')
   and (role <> 'senior_cadet' or appointment is distinct from lower(upper(trim(rank))));

-- Check: every member and what they can do now.
select full_name, role, rank, appointment,
       case when role = 'ano' or appointment in ('csuo', 'suo') then 'full command'
            when role = 'senior_cadet' then 'Command Center (assist)'
            else 'cadet' end as access
  from profiles where unit_id is not null order by role desc, full_name;
