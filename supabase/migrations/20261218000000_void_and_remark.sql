-- Phoenix: voiding questions and re-marking a test (run after the earlier migrations)
--
-- When a question in a held test turns out wrong or unanswerable, it is
-- voided for that test: everyone gets full marks for it, now and in any
-- later submission (a re-scan). After an answer key is corrected or a
-- question voided, remark_test recomputes every submitted score from the
-- answers on record.

create table if not exists test_void_questions (
  test_id uuid not null references tests (id) on delete cascade,
  question_id uuid not null references questions (id) on delete cascade,
  reason text,
  voided_by uuid references profiles (id) on delete set null,
  voided_at timestamptz not null default now(),
  primary key (test_id, question_id)
);
alter table test_void_questions enable row level security;
drop policy if exists "unit reads voided" on test_void_questions;
create policy "unit reads voided" on test_void_questions for select
  using (test_id in (select id from tests where unit_id = my_unit_id()));

-- Recomputes every submitted score of a test. Seniors / ANO, or the database owner.
create or replace function public.remark_test(tid uuid) returns int
language plpgsql security definer set search_path = public as $$
declare
  t tests%rowtype;
  n int := 0;
begin
  select * into t from tests where id = tid;
  if not found then raise exception 'Test not found'; end if;
  if auth.uid() is not null and not (is_unit_admin() and t.unit_id = my_unit_id()) then
    raise exception 'Only seniors or the ANO can re-mark a test.';
  end if;
  update test_attempts a set score = (
    select coalesce(sum(case
             when v.question_id is not null then t.marks_correct
             when aa.chosen_index is null then 0
             when aa.chosen_index = q.correct_index then t.marks_correct
             else -t.marks_wrong end), 0)
      from test_questions tq
      join questions q on q.id = tq.question_id
      left join attempt_answers aa on aa.attempt_id = a.id and aa.question_id = tq.question_id
      left join test_void_questions v on v.test_id = tid and v.question_id = tq.question_id
     where tq.test_id = tid)
  where a.test_id = tid;
  get diagnostics n = row_count;
  return n;
end $$;
grant execute on function public.remark_test(uuid) to authenticated;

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
    if exists (select 1 from test_void_questions v where v.test_id = tid and v.question_id = q.id) then
      total := total + t.marks_correct; -- a voided question: full marks for everyone
    elsif chosen is not null then
      total := total + case when chosen = q.correct_index then t.marks_correct else -t.marks_wrong end;
    end if;
  end loop;

  update test_attempts set score = total where id = attempt;
  return total;
end $$;
