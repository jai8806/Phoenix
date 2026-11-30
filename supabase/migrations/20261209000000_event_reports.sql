-- Phoenix: event reports (run after the earlier migrations)
--
-- A cadet fills in an event report (details, what happened, participants,
-- photos); the app writes the report text and makes the Word file in the
-- unit's format, with the unit's letterhead. Drafts are shared within the
-- unit so seniors can finish them.
--
-- Files (the letterhead and report photos) live in a private bucket, under a
-- folder named after the unit: "<unit id>/letterhead/…", "<unit id>/reports/…".

create table if not exists event_reports (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null default my_unit_id() references units (id) on delete cascade,
  title text not null,
  data jsonb not null default '{}',
  created_by uuid default auth.uid() references profiles (id) on delete set null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);
create index if not exists event_reports_unit on event_reports (unit_id, updated_at desc);

alter table event_reports enable row level security;
drop policy if exists "unit reads reports" on event_reports;
create policy "unit reads reports" on event_reports for select using (unit_id = my_unit_id());
drop policy if exists "members start reports" on event_reports;
create policy "members start reports" on event_reports for insert
  with check (unit_id = my_unit_id() and created_by = auth.uid());
drop policy if exists "author or seniors edit reports" on event_reports;
create policy "author or seniors edit reports" on event_reports for update
  using (unit_id = my_unit_id() and (created_by = auth.uid() or is_unit_admin()))
  with check (unit_id = my_unit_id());
drop policy if exists "author or seniors delete reports" on event_reports;
create policy "author or seniors delete reports" on event_reports for delete
  using (unit_id = my_unit_id() and (created_by = auth.uid() or is_unit_admin()));

create or replace function public.touch_event_report() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  return new;
end $$;
drop trigger if exists event_reports_touch on event_reports;
create trigger event_reports_touch before update on event_reports
  for each row execute function public.touch_event_report();

-- Private files of a unit.
insert into storage.buckets (id, name, public)
values ('unit-files', 'unit-files', false)
on conflict (id) do nothing;

drop policy if exists "unit members read unit files" on storage.objects;
create policy "unit members read unit files" on storage.objects for select to authenticated
  using (bucket_id = 'unit-files' and (storage.foldername(name))[1] = public.my_unit_id()::text);
drop policy if exists "unit members add report photos" on storage.objects;
create policy "unit members add report photos" on storage.objects for insert to authenticated
  with check (bucket_id = 'unit-files' and (storage.foldername(name))[1] = public.my_unit_id()::text
              and ((storage.foldername(name))[2] = 'reports' or public.is_unit_command()));
drop policy if exists "command replaces unit files" on storage.objects;
create policy "command replaces unit files" on storage.objects for update to authenticated
  using (bucket_id = 'unit-files' and (storage.foldername(name))[1] = public.my_unit_id()::text
         and ((storage.foldername(name))[2] = 'reports' or public.is_unit_command()));
drop policy if exists "members remove report photos" on storage.objects;
create policy "members remove report photos" on storage.objects for delete to authenticated
  using (bucket_id = 'unit-files' and (storage.foldername(name))[1] = public.my_unit_id()::text
         and ((storage.foldername(name))[2] = 'reports' or public.is_unit_command()));
