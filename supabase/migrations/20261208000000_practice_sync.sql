-- Phoenix: practice progress synced across devices (run after the earlier migrations)
--
-- Each cadet's latest answer to each practice question: right or wrong, and
-- when. The app keeps a copy on the device and merges the two (latest wins),
-- so a subject started on the phone can be finished on a laptop. Only the
-- cadet can see or change their own rows.

create table if not exists practice_answers (
  cadet_id uuid not null default auth.uid() references profiles (id) on delete cascade,
  question_id uuid not null references questions (id) on delete cascade,
  correct boolean not null,
  answered_at timestamptz not null default now(),
  primary key (cadet_id, question_id)
);

alter table practice_answers enable row level security;
drop policy if exists "own practice answers" on practice_answers;
create policy "own practice answers" on practice_answers for all
  using (cadet_id = auth.uid())
  with check (cadet_id = auth.uid());
