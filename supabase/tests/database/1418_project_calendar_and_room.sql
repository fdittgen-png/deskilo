-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The planned events without an hour on the calendar (1418): 'dated' with "whole_days" answers them on the days of the business
-- the two moments touch, in parts and each once; recorded time and sales without an hour stay out, and who asks as before is
-- answered as before. Only who may issue invoices is answered; a member sees their own events by 'mine'.
-- An event made of a booking (1418): the times are the booking's, it is filed once and only when the booking stands, by whose it is
-- or who manages the bookings; how the booking stands is told on the event, which outlives it. Rolled back.
begin;
select plan(43);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-1418' || lpad(n::text, 8, '0'))::uuid;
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
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'days1418-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions, vat_regime) values
  (pg_temp.u(101), 'Days 1418', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"invoicing": true, "standaloneInvoicing": true, "projectTime": true}',
   '{"admin": ["viewFinances"], "co_owner": ["recordProjectTime"]}', 'not_subject'),
  (pg_temp.u(102), 'Days 1418 elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"standaloneInvoicing": true}', '{}', 'not_subject');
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

-- a place reserved for a project -----------------------------------------------------------------------------------------------------
update public.workspaces set feature_flags = feature_flags || '{"placeBooking": true}',
  role_permissions = '{"admin": ["viewFinances", "issueInvoices"], "co_owner": ["recordProjectTime", "makeReservations"]}' where id = pg_temp.u(101);
insert into public.levels (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'Ground floor');
insert into public.reservations (id, workspace_id, member_id, starts_at, ends_at, status, space_label)
select pg_temp.u(r.id), pg_temp.u(r.w), pg_temp.u(r.m), r.s::timestamptz, r.e::timestamptz, r.status, 'Room 4' from (values
  (701, 101, 203, '2026-11-10 09:00+01', '2026-11-10 11:30+01', 'reserved'), (702, 101, 204, '2026-11-11 14:00+01', '2026-11-11 16:00+01', 'reserved'),
  (703, 101, 203, '2026-11-12 09:00+01', '2026-11-12 10:00+01', 'reserved'), (704, 102, 205, '2026-11-13 09:00+01', '2026-11-13 10:00+01', 'reserved'),
  (705, 101, 203, '2026-11-14 09:00+01', '2026-11-14 10:00+01', 'cancelled'), (706, 101, 203, '2026-11-15 09:00+01', '2026-11-15 10:00+01', 'reserved')) r(id, w, m, s, e, status);
-- person n files booking r as the event with this id, sending an hour that is not the booking's
create function pg_temp.tie(n int, r int, id int, project int default 1001) returns text language sql as $f$
  select pg_temp.got(n, 'add', jsonb_build_object('id', pg_temp.u(id), 'project', pg_temp.u(project), 'kind', 'Event', 'label', 'Room', 'reservation', pg_temp.u(r),
    'day', '2026-12-01', 'at_time', '2026-12-01T08:00Z', 'minutes', 5))
$f$;
-- what a reader is told of the booking on the event with this id, in the operation asked
create function pg_temp.told(n int, op text, id int) returns jsonb language sql as $f$
  select e -> 'booking' from jsonb_array_elements(pg_temp.got(n, op, case op when 'mine' then '{}' when 'list' then '{}'
     when 'dated' then '{"from": "2026-11-01T00:00Z", "to": "2026-12-01T00:00Z"}' else jsonb_build_object('project', pg_temp.u(1001)) end)::jsonb
     -> case op when 'mine' then 'events' else 'entries' end) e where e ->> 'id' = pg_temp.u(id)::text
$f$;

select is(pg_temp.tie(3, 701, 801), '{}', 'a member files the place they reserved');
select results_eq($q$select day, at_time, minutes, worker from public.project_entries where id = pg_temp.u(801)$q$,
  $q$values (date '2026-11-10', timestamptz '2026-11-10 09:00+01', 150, pg_temp.u(203))$q$, 'the event carries the times of the booking whatever was sent');
select is(pg_temp.tie(3, 701, 801), '{"replayed": true}', 'the same request again is answered');
select is(pg_temp.tie(3, 701, 802), '{"replayed": true}', 'and so is another one for the same booking');
select is(pg_temp.tie(1, 701, 803), '{"replayed": true}', 'also from who may issue invoices');
select is((select count(*) from public.project_entries where reservation = pg_temp.u(701)), 1::bigint, 'one booking is one event');
select is(pg_temp.tie(3, 702, 804), 'DKN01', 'the booking of somebody else is refused');
select is(pg_temp.tie(2, 702, 804), 'DKN01', 'also to who may issue invoices and does not manage the bookings');
select is(pg_temp.tie(3, 706, 804, 1002), 'DKN01', 'and a project whose team does not name them');
select is(pg_temp.tie(5, 701, 804), 'DKN01', 'the owner of another business is refused');
select is(pg_temp.tie(1, 704, 804), 'DKG11', 'a booking of another business does not exist here');
select is(pg_temp.tie(3, 705, 804), 'DKG11', 'a cancelled booking makes no event');
select is(pg_temp.tie(1, 702, 804), '{}', 'who manages the bookings files the one of a member');
select is((select worker from public.project_entries where id = pg_temp.u(804)), pg_temp.u(204), 'and the event is that member''s');

-- two people want the same place at the same hour: one booking and one event
insert into public.reservations (id, workspace_id, member_id, level_id, starts_at, ends_at, status)
values (pg_temp.u(707), pg_temp.u(101), pg_temp.u(203), pg_temp.u(601), '2026-11-16 09:00+01', '2026-11-16 10:00+01', 'reserved');
select throws_ok($q$insert into public.reservations (id, workspace_id, member_id, level_id, starts_at, ends_at, status)
  values (pg_temp.u(708), pg_temp.u(101), pg_temp.u(204), pg_temp.u(601), '2026-11-16 09:30+01', '2026-11-16 10:30+01', 'reserved')$q$, '23P01', null, 'the second person does not get the place');
select is(array[pg_temp.tie(3, 707, 807), pg_temp.tie(4, 708, 808, 1002)], array['{}', 'DKG11'], 'and only the booking that stands becomes an event');

-- a place that needs a decision
delete from public.events where reservation_id = pg_temp.u(703);
insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, reservation_id, status)
values (pg_temp.u(101), 'space_reservation', 'created', pg_temp.u(203), pg_temp.u(203), pg_temp.u(703), 'pending');
select is(pg_temp.tie(3, 703, 805), 'DKG11', 'nothing is filed while the place awaits a decision');
update public.events set status = 'applied' where reservation_id = pg_temp.u(703);
select is(pg_temp.tie(3, 703, 805), '{}', 'and it is once the booking stands');

-- who reads what of it
select is(pg_temp.told(3, 'mine', 801), jsonb_build_object('id', pg_temp.u(701), 'state', 'reserved', 'moved', false), 'the member is told which booking it is');
select is(array[pg_temp.told(2, 'entries', 801), pg_temp.told(2, 'dated', 801), pg_temp.told(2, 'list', 801)],
  array_fill('{"state": "reserved", "moved": false}'::jsonb, array[3]), 'who may not manage the bookings reads that a place is reserved, everywhere without its id');
select ok(pg_temp.got(1, 'list', '{}')::jsonb #> '{entries,0}' ? 'label' and not pg_temp.got(1, 'list', '{}')::jsonb #> '{entries,0}' ? 'reservation', 'the answer to older apps has no new column');

-- a cancelled booking keeps its event; time made of an event keeps the booking's times and is one entry, however many people sat there
update public.reservations set status = 'cancelled' where id = pg_temp.u(701);
select is(pg_temp.told(1, 'entries', 801) ->> 'state', 'cancelled', 'a cancelled booking is told on its event');
select pg_temp.got(1, 'convert', jsonb_build_object('id', pg_temp.u(804), 'project', pg_temp.u(1001), 'kind', 'Time', 'label', 'Meeting', 'day', '2026-11-30', 'minutes', 5, 'sell', 80));
select results_eq($q$select kind, day, minutes from public.project_entries where reservation = pg_temp.u(702)$q$,
  $q$values ('Time', date '2026-11-11', 120)$q$, 'a room turned into time is one entry with the times of the booking');

-- an assistant, a function that is off, a right that was taken
create function pg_temp.assistant(n int) returns text language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'client_id', 'assistant')::text, true);
  return public.project_work_v1(pg_temp.u(101), 'add', jsonb_build_object('id', pg_temp.u(806), 'project', pg_temp.u(1001), 'kind', 'Event', 'label', 'Room', 'reservation', pg_temp.u(706)))::text;
exception when others then return 'refused';
end
$f$;
select is(array[pg_temp.assistant(1), pg_temp.assistant(3)], array['refused', 'refused'], 'an assistant files nothing');
update public.workspaces set role_permissions = '{"admin": ["viewFinances"], "co_owner": ["recordProjectTime"]}' where id = pg_temp.u(101);
select is(pg_temp.tie(3, 706, 806), 'DKN01', 'who may not book files no booking');

-- a member takes out the event of their booking: the booking stays
select pg_temp.got(3, 'remove', jsonb_build_object('id', pg_temp.u(805), 'project', pg_temp.u(1001)));
select is((select r.status || ' ' || count(e.id) from public.reservations r left join public.project_entries e on e.reservation = r.id where r.id = pg_temp.u(703) group by r.status),
  'reserved 0', 'the event is out and the booking stands');
delete from public.project_entries where id in (pg_temp.u(801), pg_temp.u(804), pg_temp.u(807));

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
