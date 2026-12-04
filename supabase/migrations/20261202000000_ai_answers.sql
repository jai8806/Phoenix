-- Phoenix: précis questions usable straight away (run after the earlier migrations)
--
-- The précis prints no answer key. Instead of waiting for someone to approve
-- each question, an answer is set from the précis passages by AI and the
-- question goes live, marked "not checked". Seniors (or the ANO) confirm or
-- correct any of them later; a correction becomes the unit's own copy, which
-- then replaces the shared question for that unit.

alter table questions add column if not exists answer_checked boolean not null default true;
alter table questions add column if not exists answer_note text; -- how the answer was set, e.g. 'AI · both models agree'

-- Questions still to check: drafts with no answer, and AI answers nobody has
-- confirmed, that this unit hasn't adopted yet. Unsure AI answers first.
create or replace function public.review_queue(max_rows int default 50)
returns setof questions
language sql stable set search_path = public as $$
  select q.* from questions q
  where q.unit_id is null
    and (q.status = 'draft' or (q.status = 'approved' and not q.answer_checked))
    and not exists (select 1 from questions a where a.unit_id = my_unit_id() and a.adopted_from = q.id)
  order by q.status = 'approved', coalesce(q.answer_note, '') not like '%check%', q.subject, q.explanation, q.created_at
  limit least(max_rows, 200)
$$;

-- Confirm or correct a question. For a shared question this makes (or
-- updates) the unit's own checked copy; for the unit's own question it edits
-- it in place. The wording and options can be corrected too.
drop function if exists public.adopt_question(uuid, smallint, text);
create or replace function public.adopt_question(qid uuid, answer smallint, note text default null,
                                                 new_prompt text default null, new_options text[] default null)
returns uuid
language plpgsql security definer set search_path = public as $$
declare
  src questions%rowtype;
  opts text[];
  new_id uuid;
begin
  if not is_unit_admin() then
    raise exception 'Only the ANO or a senior cadet can approve questions';
  end if;
  select * into src from questions where id = qid and (unit_id is null or unit_id = my_unit_id());
  if not found then raise exception 'Question not found'; end if;
  opts := coalesce(new_options, src.options);
  if array_length(opts, 1) < 2 or (select count(distinct trim(o)) from unnest(opts) o) <> array_length(opts, 1)
     or exists (select 1 from unnest(opts) o where trim(o) = '') then
    raise exception 'Give at least two different options';
  end if;
  if answer < 0 or answer >= array_length(opts, 1) then
    raise exception 'Answer must be one of the options';
  end if;
  if src.unit_id is not null then
    update questions set correct_index = answer, prompt = coalesce(nullif(trim(new_prompt), ''), prompt),
                         options = opts, answer_checked = true, status = 'approved'
      where id = qid;
    return qid;
  end if;
  insert into questions (unit_id, subject, wing, prompt, options, correct_index, explanation, status,
                         source_page, adopted_from, created_by, answer_checked)
  values (my_unit_id(), src.subject, src.wing, coalesce(nullif(trim(new_prompt), ''), src.prompt), opts, answer,
          coalesce(nullif(trim(note), ''), src.explanation), 'approved', src.source_page, src.id, auth.uid(), true)
  on conflict (unit_id, adopted_from) where adopted_from is not null
    do update set correct_index = excluded.correct_index, prompt = excluded.prompt, options = excluded.options,
                  explanation = excluded.explanation, answer_checked = true
  returning id into new_id;
  return new_id;
end $$;

grant execute on function public.adopt_question(uuid, smallint, text, text, text[]) to authenticated;
