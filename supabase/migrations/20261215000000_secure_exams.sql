-- Phoenix: secure exams (run after the earlier migrations)
--
-- On the Android app an exam is sat offline: the paper only shows while the
-- phone has no internet, with screenshots and screen reading blocked. The
-- phone counts how often the cadet left the app (focus_lost_count, already
-- kept) and how often it went online during the exam (new), and sends both
-- with the answers. The CSUO / SUO see them in the results.

alter table test_attempts add column if not exists went_online_count int not null default 0;

drop function if exists public.submit_attempt(uuid, jsonb, int, text, text, int, int);
create or replace function public.submit_attempt(
  tid uuid,
  answers jsonb,
  focus_lost int default 0,
  sheet_path text default null,
  set_label text default null,
  scan_flags int default 0,
  corrected int default 0,
  went_online int default 0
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
  if t.closes_at is not null and now() > t.closes_at + interval '5 minutes' then
    raise exception 'This test has closed';
  end if;
  if exists (select 1 from test_attempts where test_id = tid and cadet_id = auth.uid()) then
    raise exception 'You have already taken this test';
  end if;
  if sheet_path is not null and sheet_path not like my_unit_id()::text || '/' || tid::text || '/' || auth.uid()::text || '%' then
    raise exception 'That sheet photo is not yours';
  end if;

  insert into test_attempts (test_id, cadet_id, submitted_at, focus_lost_count, sheet_path, set_label, scan_flags, corrected,
                             went_online_count)
  values (tid, auth.uid(), now(), coalesce(focus_lost, 0), sheet_path, set_label, coalesce(scan_flags, 0), coalesce(corrected, 0),
          greatest(coalesce(went_online, 0), 0))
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

grant execute on function public.submit_attempt(uuid, jsonb, int, text, text, int, int, int) to authenticated;
