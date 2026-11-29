-- Phoenix: cadet records for nominal rolls (run after the earlier migrations)
--
-- Every detail a unit office asks for in a nominal roll (regimental number,
-- parents, address, Aadhaar, bank), one row per cadet, whether or not the
-- cadet uses the app. This is the most sensitive data in Phoenix: only the
-- ANO, CSUO and SUO can read or change it.

create table if not exists cadet_records (
  id uuid primary key default gen_random_uuid(),
  unit_id uuid not null references units (id) on delete cascade,
  regt_no text not null,
  enrol_year smallint not null,
  wing text not null check (wing in ('SD', 'SW')),
  rank text not null default 'CDT',
  name text not null,
  gender text check (gender in ('M', 'F')),
  father_name text, father_occupation text, father_phone text,
  mother_name text, mother_occupation text,
  permanent_address text, temporary_address text,
  dob date, mobile text, email text, blood_group text,
  food text check (food in ('Veg', 'Non-Veg')),
  department text, year_of_study text,
  aadhaar text, pan text,
  bank_name text, branch text, account_no text, account_holder text, account_type text, ifsc text, micr text,
  a_cert boolean, a_grade text, b_cert boolean, b_grade text,
  enrolled_on date,
  camps_attended smallint,
  remarks text,
  updated_at timestamptz not null default now(),
  updated_by uuid references profiles (id) on delete set null,
  unique (unit_id, regt_no)
);
create index if not exists cadet_records_unit on cadet_records (unit_id, enrol_year, wing);

alter table cadet_records enable row level security;
drop policy if exists "command reads cadet records" on cadet_records;
create policy "command reads cadet records" on cadet_records for select
  using (is_unit_command() and unit_id = my_unit_id());
drop policy if exists "command writes cadet records" on cadet_records;
create policy "command writes cadet records" on cadet_records for all
  using (is_unit_command() and unit_id = my_unit_id())
  with check (is_unit_command() and unit_id = my_unit_id());

create or replace function public.touch_cadet_record() returns trigger
language plpgsql as $$
begin
  new.updated_at := now();
  new.updated_by := auth.uid();
  return new;
end $$;
drop trigger if exists cadet_records_touch on cadet_records;
create trigger cadet_records_touch before insert or update on cadet_records
  for each row execute function public.touch_cadet_record();
