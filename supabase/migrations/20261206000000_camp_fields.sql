-- Phoenix: details the camp forms ask for (run after the earlier migrations).
-- Height, colour of eyes and identification marks go on the camp identity
-- card; swimmer and class (semester) on the AJI nominal roll.
alter table cadet_records add column if not exists height_cm smallint check (height_cm between 100 and 230);
alter table cadet_records add column if not exists eye_colour text;
alter table cadet_records add column if not exists id_marks text;
alter table cadet_records add column if not exists swimmer boolean;
alter table cadet_records add column if not exists semester text;
