-- Phoenix: let a cadet scan their OMR sheet again (run after the earlier migrations)
--
-- When a sheet photo was read wrong and already submitted, a senior or the
-- ANO allows a re-scan from the results: the attempt is removed and the
-- cadet can scan and submit again for the next 30 minutes, even after the
-- upload window has closed. Cadets can't do this themselves, so nobody
-- re-marks their sheet after seeing a score.

create table if not exists test_rescans (
  test_id uuid not null references tests (id) on delete cascade,
  cadet_id uuid not null references profiles (id) on delete cascade,
  until timestamptz not null,
  granted_by uuid references profiles (id) on delete set null,
  granted_at timestamptz not null default now(),
  primary key (test_id, cadet_id)
);
alter table test_rescans enable row level security;
drop policy if exists "own or admin read rescans" on test_rescans;
create policy "own or admin read rescans" on test_rescans for select
  using (cadet_id = auth.uid() or (is_unit_admin() and test_id in (select id from tests where unit_id = my_unit_id())));

create or replace function public.allow_rescan(tid uuid, cadet uuid, minutes int default 30)
returns timestamptz
language plpgsql security definer set search_path = public as $$
declare until_at timestamptz := now() + make_interval(mins => greatest(5, least(coalesce(minutes, 30), 240)));
begin
  if not is_unit_admin() then raise exception 'Only seniors or the ANO can allow a re-scan.'; end if;
  if not exists (select 1 from tests where id = tid and unit_id = my_unit_id()) then raise exception 'Test not found'; end if;
  if not exists (select 1 from profiles where id = cadet and unit_id = my_unit_id()) then raise exception 'Cadet not found'; end if;
  delete from test_attempts where test_id = tid and cadet_id = cadet;
  insert into test_rescans (test_id, cadet_id, until, granted_by) values (tid, cadet, until_at, auth.uid())
  on conflict (test_id, cadet_id) do update set until = excluded.until, granted_by = excluded.granted_by, granted_at = now();
  return until_at;
end $$;
grant execute on function public.allow_rescan(uuid, uuid, int) to authenticated;

create or replace function public.submit_attempt(
  tid uuid,
  answers jsonb,
  focus_lost int default 0,
  sheet_path text default null,
  set_label text default null,
  scan_flags int default 0,
  corrected int default 0,
  went_online int default 0,
  away_seconds int default 0
)
returns numeric
language plpgsql security definer set search_path = public as $$
declare
  t tests%rowtype;
  attempt uuid;
  total numeric := 0;
  q record;
  chosen int;
begin
  select * into t from tests where id = tid and unit_id = my_unit_id();
  if not found then raise exception 'Test not found'; end if;
  if t.mode = 'omr' and t.started_at is null then raise exception 'This exam has not started yet'; end if;
  if t.opens_at is not null and now() < t.opens_at then raise exception 'This test has not opened yet'; end if;
  if t.closes_at is not null and now() > t.closes_at + interval '5 minutes'
     and not exists (select 1 from test_rescans r where r.test_id = tid and r.cadet_id = auth.uid() and r.until > now()) then
    raise exception 'This test has closed';
  end if;
  if exists (select 1 from test_attempts where test_id = tid and cadet_id = auth.uid()) then
    raise exception 'You have already taken this test';
  end if;
  if sheet_path is not null and sheet_path not like my_unit_id()::text || '/' || tid::text || '/' || auth.uid()::text || '%' then
    raise exception 'That sheet photo is not yours';
  end if;

  insert into test_attempts (test_id, cadet_id, submitted_at, focus_lost_count, sheet_path, set_label, scan_flags, corrected,
                             went_online_count, away_seconds)
  values (tid, auth.uid(), now(), coalesce(focus_lost, 0), sheet_path, set_label, coalesce(scan_flags, 0), coalesce(corrected, 0),
          greatest(coalesce(went_online, 0), 0), greatest(coalesce(away_seconds, 0), 0))
  returning id into attempt;

  for q in select qu.id, qu.correct_index from test_questions tq join questions qu on qu.id = tq.question_id
           where tq.test_id = tid loop
    chosen := (answers ->> q.id::text)::int;
    insert into attempt_answers (attempt_id, question_id, chosen_index) values (attempt, q.id, chosen);
    if chosen is not null then
      total := total + case when chosen = q.correct_index then t.marks_correct else -t.marks_wrong end;
    end if;
  end loop;

  update test_attempts set score = total where id = attempt;
  return total;
end $$;
