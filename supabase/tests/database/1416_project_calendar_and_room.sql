-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The planned events without an hour on the calendar (1416): 'dated' with "whole_days" answers them on the days of the business
-- the two moments touch, in parts and each once; recorded time and sales without an hour stay out, and who asks as before is
-- answered as before. Only who may issue invoices is answered; a member sees their own events by 'mine'. Rolled back.
begin;
select plan(17);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1416' || lpad(n::text, 8, '0'))::uuid;
$$;
-- what person n is answered in business w, or the code of the refusal
create function pg_temp.got(n int, op text, data jsonb, w int default 101) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated')::text, true);
  return public.project_work_v1(pg_temp.u(w), op, data)::text;
exception when others then return sqlstate;
end
$f$;
-- the labels person n reads between two moments, whole days with them
create function pg_temp.labels(n int, since text, until text, whole boolean default true) returns text language sql as $f$
  select string_agg(e.x ->> 'label', ' ' order by e.o) from jsonb_array_elements(pg_temp.got(n, 'dated',
    jsonb_build_object('from', since, 'to', until) || case when whole then '{"whole_days": true}' else '{}'::jsonb end)::jsonb -> 'entries')
    with ordinality e(x, o)
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days1416-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions, vat_regime) values
  (pg_temp.u(101), 'Days 1416', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "projectTime": true}',
   '{"admin": ["viewFinances"], "co_owner": ["recordProjectTime"]}', 'not_subject'),
  (pg_temp.u(102), 'Days 1416 elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, co_owner, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'none', 'active', '2026-01-01'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', 'active', '2026-01-01'),
  (pg_temp.u(206), pg_temp.u(101), pg_temp.u(6), false, false, 'none', 'active', '2026-01-01'),
  (pg_temp.u(205), pg_temp.u(102), pg_temp.u(5), true, true, 'none', 'active', '2026-01-01');
insert into public.freelance_projects (id, workspace_id, customer, title, starts)
select pg_temp.u(1000 + n), pg_temp.u(101), pg_temp.u(206), 'Project ' || n, date '2026-01-01' from generate_series(1, 100) n;
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, at_time, sell, worker) values
  (pg_temp.u(301), pg_temp.u(101), pg_temp.u(1001), 'Partner', 'Builder', '2026-01-01', 60, null, 80, pg_temp.u(203)),
  (pg_temp.u(302), pg_temp.u(101), pg_temp.u(1002), 'Partner', 'Painter', '2026-01-01', 60, null, 80, pg_temp.u(204)),
  (pg_temp.u(303), pg_temp.u(101), pg_temp.u(1001), 'Event', 'saturday', '2026-10-24', 30, null, null, null),
  (pg_temp.u(304), pg_temp.u(101), pg_temp.u(1001), 'Event', 'sunday', '2026-10-25', 30, null, null, pg_temp.u(203)),
  (pg_temp.u(305), pg_temp.u(101), pg_temp.u(1001), 'Event', 'timed', '2026-10-25', 60, '2026-10-25 09:00+01', null, null),
  (pg_temp.u(306), pg_temp.u(101), pg_temp.u(1001), 'Event', 'monday', '2026-10-26', 30, null, null, null),
  (pg_temp.u(307), pg_temp.u(101), pg_temp.u(1001), 'Time', 'recorded', '2026-10-25', 60, null, 80, null),
  (pg_temp.u(308), pg_temp.u(101), pg_temp.u(1001), 'Sale', 'sold', '2026-10-25', 60, null, 80, null);

-- the clocks change in the night to Sunday 25 October: the day lasts from 22:00 to 23:00 UTC of the next evening
select is(pg_temp.labels(1, '2026-10-24T22:00Z', '2026-10-25T23:00Z'), 'sunday timed', 'the day of 25 hours has its event once, before those with an hour');
select is(pg_temp.labels(1, '2026-10-23T22:00Z', '2026-10-24T22:00Z'), 'saturday', 'a range that ends at midnight does not touch the next day');
select is(pg_temp.labels(1, '2026-10-23T22:00Z', '2026-10-26T23:00Z'), 'saturday sunday timed monday', 'a week holds each event once, and no time or sale without an hour');
select is(pg_temp.labels(1, '2026-10-25T12:00Z', '2026-10-25T13:00Z'), 'sunday', 'an hour of a day touches the day');
select is(pg_temp.labels(1, '2026-10-24T22:00Z', '2026-10-25T23:00Z', false), 'timed', 'who asks as before is answered as before');
select is(pg_temp.got(1, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}')::jsonb -> 'total', '2'::jsonb, 'the number counts both');
select is(pg_temp.got(1, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}')::jsonb #> '{entries,0,at_time}', 'null'::jsonb, 'no hour is made up');

-- the rights: the door refuses everybody who may not issue invoices as it did before
select is(pg_temp.got(2, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}'), 'P0001', 'who sees the finances and may not invoice is refused');
select is(pg_temp.got(3, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}'), 'P0001', 'a member on the team is refused the work of all');
select is(pg_temp.got(6, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}'), 'P0001', 'a member without a right is refused');
select is(pg_temp.got(5, 'dated', '{"from": "2026-10-24T22:00Z", "to": "2026-10-25T23:00Z", "whole_days": true}'), 'P0001', 'the owner of another business is refused');
select is(pg_temp.got(3, 'mine', '{}')::jsonb #>> '{events,0,label}', 'sunday', 'the member on the team is told the event they do');
select is(jsonb_array_length(pg_temp.got(4, 'mine', '{}')::jsonb -> 'events'), 0, 'a member of another team none of it');
select is(pg_temp.got(6, 'mine', '{}'), 'DKN01', 'and who records no time is refused');

-- 8,000 entries: half of them events without an hour, 1,200 of these in one month
insert into public.project_entries (id, workspace_id, project, kind, label, day, minutes, at_time, sell)
select pg_temp.u(10000 + n), pg_temp.u(101), pg_temp.u(1001 + n % 100), case when n % 2 = 0 then 'Event' else 'Time' end, 'Work ' || n,
   case when n <= 2400 then date '2026-03-01' + n % 31 else date '2026-04-01' + n % 180 end, 60,
   case when n % 2 = 1 then (case when n <= 2400 then date '2026-03-01' + n % 31 else date '2026-04-01' + n % 180 end) + interval '9 hours' end,
   case when n % 2 = 1 then 80 end
  from generate_series(1, 8000) n;
create temporary table part as
with recursive p(n, answer) as (
  select 1, pg_temp.got(1, 'dated', '{"from": "2026-02-28T23:00Z", "to": "2026-03-31T22:00Z", "whole_days": true}')::jsonb
  union all
  select n + 1, pg_temp.got(1, 'dated', '{"from": "2026-02-28T23:00Z", "to": "2026-03-31T22:00Z", "whole_days": true}' || jsonb_build_object('after', answer -> 'next'))::jsonb
    from p where jsonb_typeof(answer -> 'next') = 'object' and n < 9)
select * from p;
select is((select string_agg(jsonb_array_length(answer -> 'entries')::text, ' ' order by n) from part), '1000 1000 400', 'a full month comes in parts');
select is((select count(distinct e ->> 'id') from part, jsonb_array_elements(answer -> 'entries') e), 2400::bigint, 'and holds each entry once');
select is((select count(*) from part, jsonb_array_elements(answer -> 'entries') e where e ->> 'at_time' is null), 1200::bigint, 'its events without an hour among them');

select * from finish();
rollback;
