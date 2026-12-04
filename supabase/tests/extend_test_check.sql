-- Extra time: paper and upload for an OMR mock, deadline for an app test; cadets can't.
\set ON_ERROR_STOP on
begin;
insert into institutions (id, name) values ('00000000-0000-0000-0000-0000000000a1', 'Demo');
insert into units (id, institution_id, name, wing) values ('00000000-0000-0000-0000-0000000000b1','00000000-0000-0000-0000-0000000000a1','Unit A','army');
insert into auth.users (id, email) values ('00000000-0000-0000-0000-000000000001','suo@a'), ('00000000-0000-0000-0000-000000000002','c@a');
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1', role='senior_cadet' where id='00000000-0000-0000-0000-000000000001';
update profiles set unit_id='00000000-0000-0000-0000-0000000000b1' where id='00000000-0000-0000-0000-000000000002';
-- An OMR mock started 3 h ago: paper 180 min, uploads close in 20 min.
insert into tests (id, unit_id, title, duration_minutes, marks_correct, marks_wrong, mode, started_at, closes_at) values
 ('00000000-0000-0000-0000-0000000000e1','00000000-0000-0000-0000-0000000000b1','Mock',180,2,0.5,'omr', now() - interval '180 minutes', now() + interval '20 minutes'),
 ('00000000-0000-0000-0000-0000000000e2','00000000-0000-0000-0000-0000000000b1','Quiz',30,2,0,'app', null, now() - interval '1 hour');
grant usage on schema public, auth to authenticated; grant all on all tables in schema public to authenticated;
grant all on all sequences in schema public to authenticated; grant execute on all functions in schema public, auth to authenticated;
set local role authenticated;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000002';
do $$ begin
  begin perform extend_test('00000000-0000-0000-0000-0000000000e1', 10); raise exception 'cadet extended';
  exception when raise_exception then if sqlerrm = 'cadet extended' then raise; end if; end;
end $$;
set local request.jwt.claim.sub = '00000000-0000-0000-0000-000000000001';
select extend_test('00000000-0000-0000-0000-0000000000e1', paper_minutes => 15);
select extend_test('00000000-0000-0000-0000-0000000000e1', upload_minutes => 10);
select extend_test('00000000-0000-0000-0000-0000000000e2', upload_minutes => 30);
reset role;
do $$ declare m tests%rowtype; q tests%rowtype; begin
  select * into m from tests where id = '00000000-0000-0000-0000-0000000000e1';
  if m.duration_minutes <> 195 then raise exception 'paper not extended: %', m.duration_minutes; end if;
  -- uploads closed 20 min from the start of the test; +15 paper +10 upload = about 45 min from now
  if m.closes_at < now() + interval '44 minutes' or m.closes_at > now() + interval '46 minutes' then raise exception 'upload window wrong: %', m.closes_at; end if;
  select * into q from tests where id = '00000000-0000-0000-0000-0000000000e2';
  -- the deadline had passed: 30 min from now
  if q.closes_at < now() + interval '29 minutes' or q.closes_at > now() + interval '31 minutes' then raise exception 'deadline wrong: %', q.closes_at; end if;
end $$;
select 'extend test check passed' as result;
rollback;
