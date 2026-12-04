-- Phoenix: extra time for everyone (run after the earlier migrations)
--
-- A senior or the ANO gives the whole unit extra time:
--  - an OMR mock: more paper time (the paper and the upload window both move
--    later), and/or more upload time (also after uploads have closed);
--  - a test taken in the app: a later deadline.
-- Returns the new closing time.

create or replace function public.extend_test(tid uuid, paper_minutes int default 0, upload_minutes int default 0)
returns timestamptz
language plpgsql security definer set search_path = public as $$
declare
  t tests%rowtype;
  p int := greatest(coalesce(paper_minutes, 0), 0);
  u int := greatest(coalesce(upload_minutes, 0), 0);
begin
  select * into t from tests where id = tid and unit_id = my_unit_id();
  if not found then raise exception 'Test not found'; end if;
  if not is_unit_admin() then raise exception 'Only seniors or the ANO can give extra time.'; end if;
  if p + u = 0 then raise exception 'Choose how many minutes to add.'; end if;
  if p + u > 600 then raise exception 'That is more than 10 hours of extra time.'; end if;

  if t.mode = 'omr' then
    if t.started_at is null then raise exception 'Start the exam first.'; end if;
    -- The paper runs longer; the upload window keeps its length after it, plus any extra.
    update tests
       set duration_minutes = duration_minutes + p,
           closes_at = greatest(coalesce(closes_at, now()) + make_interval(mins => p),
                                case when u > 0 then now() else '-infinity'::timestamptz end)
                       + make_interval(mins => u)
     where id = tid
    returning * into t;
  else
    -- A test in the app: the deadline moves (from now if it has already passed).
    update tests
       set closes_at = greatest(coalesce(closes_at, now()), now()) + make_interval(mins => p + u)
     where id = tid
    returning * into t;
  end if;
  return t.closes_at;
end $$;
grant execute on function public.extend_test(uuid, int, int) to authenticated;
