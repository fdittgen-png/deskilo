-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A whole level booked at the tablet waits for a decision where the business has a rule for whole spaces, and kiosk_act
-- says so with "pending": true. Without that rule it is booked at once. A check-in of a booking that exists already and a
-- seat never wait. The time zone of the business is chosen so that its local time is between 12:00 and 13:00 whenever
-- the test runs: a walk-up never runs over midnight. Rolled back.
begin;
select plan(14);

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000009770' || p)::uuid $$;
-- an hour of the business's day, p_days days from today
create function pg_temp.at(p_hour int, p_days int) returns timestamptz language sql as $$
  select ((now() at time zone current_setting('t.tz'))::date + p_days + make_interval(hours => p_hour))
         at time zone current_setting('t.tz') $$;
-- what kiosk_act answers the tablet
create function pg_temp.tablet(p_badge text, p_action text, p_seat uuid, p_level uuid, p_from timestamptz, p_to timestamptz)
returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a5'), 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
  v := public.kiosk_act(pg_temp.u('01'), p_badge, p_action, p_seat, p_from, p_to, p_level);
  execute 'reset role';
  return v;
end $$;
-- the event of the booking p_answer names: its kind and its state
create function pg_temp.told(p_answer jsonb) returns text language sql as $$
  select string_agg(e.type || ' ' || e.status, ', ' order by e.created_at) from public.events e
   where e.reservation_id = (p_answer ->> 'reservation_id')::uuid and e.action = 'created' $$;
grant execute on all functions in schema pg_temp to authenticated;

-- Etc/GMT-n is n hours EAST of Greenwich: the zone where it is now between 12:00 and 13:00
select set_config('t.tz', 'Etc/GMT' || case when h < 12 then '-' || (12 - h) when h > 12 then '+' || (h - 12) else '' end, true)
  from (select extract(hour from now() at time zone 'UTC')::int as h) x;

-- a1 the owner, a2 to a4 members who may book a level, a5 the tablet
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(s), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       s || '@level-at-the-tablet.test', '', now(), now(), now()
  from unnest(array['a1', 'a2', 'a3', 'a4', 'a5']) s;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
select pg_temp.u(w), 'Tablet ' || w, 'FR', 'EUR', current_setting('t.tz'), pg_temp.u('a1'),
       '{"levelBooking": true, "kioskMode": true, "placeBooking": true}', '{"member": ["makeReservations"]}'
  from unnest(array['01', '02']) w;
update public.workspaces set booking_rules = booking_rules ||
  '{"open_weekdays":[1,2,3,4,5,6,7],"granularity":"flexible","work_start_minutes":0,"work_end_minutes":1440,"min_duration_minutes":1}'
 where id = pg_temp.u('01');
insert into public.members (id, workspace_id, user_id, status, is_owner, is_admin, is_kiosk, can_reserve_level) values
  (pg_temp.u('b1'), pg_temp.u('01'), pg_temp.u('a1'), 'active', true, true, false, true),
  (pg_temp.u('b2'), pg_temp.u('01'), pg_temp.u('a2'), 'active', false, false, false, true),
  (pg_temp.u('b3'), pg_temp.u('01'), pg_temp.u('a3'), 'active', false, false, false, true),
  (pg_temp.u('b4'), pg_temp.u('01'), pg_temp.u('a4'), 'active', false, false, false, true),
  (pg_temp.u('b5'), pg_temp.u('01'), pg_temp.u('a5'), 'active', false, false, true, false);
insert into public.member_badges (workspace_id, member_id, token_hash)
select pg_temp.u('01'), pg_temp.u(m), public.badge_token_hash('977-' || m) from unnest(array['b2', 'b3', 'b4']) m;
-- the levels L1, with the seat S1, and L2
insert into public.levels (id, workspace_id, name, bookable_as_whole) values
  (pg_temp.u('11'), pg_temp.u('01'), 'L1', true), (pg_temp.u('21'), pg_temp.u('01'), 'L2', true);
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u('12'), pg_temp.u('01'), pg_temp.u('11'), 'O1', 0, 0, 10, 10);
insert into public.desks (id, workspace_id, office_id, x, y, w, h) values
  (pg_temp.u('13'), pg_temp.u('01'), pg_temp.u('12'), 1, 1, 4, 2);
insert into public.seats (id, workspace_id, desk_id, x, y) values (pg_temp.u('14'), pg_temp.u('01'), pg_temp.u('13'), 1, 1);

-- ── with a rule for whole spaces ─────────────────────────────────────────────
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u('01'), 'space_reservation')
on conflict do nothing;

select set_config('t.level', pg_temp.tablet('977-b2', 'reserve', null, pg_temp.u('11'), pg_temp.at(9, 1), pg_temp.at(10, 1))::text, true);
select is(current_setting('t.level')::jsonb -> 'pending', 'true'::jsonb, 'a level reserved at the tablet: the answer says it waits');
select is(pg_temp.told(current_setting('t.level')::jsonb), 'space_reservation pending', 'and a decision is asked for it');
select is((select status from public.reservations where id = (current_setting('t.level')::jsonb ->> 'reservation_id')::uuid),
  'reserved', 'the level is held while it waits');

select set_config('t.walk', pg_temp.tablet('977-b3', 'check_in', null, pg_temp.u('21'), now(), now() + interval '1 hour')::text, true);
select is(current_setting('t.walk')::jsonb -> 'pending', 'true'::jsonb, 'a level taken by a walk-up waits too');
select is(pg_temp.told(current_setting('t.walk')::jsonb), 'space_reservation pending', 'and a decision is asked for it');

-- a booking of the level that exists already
insert into public.reservations (id, workspace_id, member_id, level_id, starts_at, ends_at, status) values
  (pg_temp.u('31'), pg_temp.u('01'), pg_temp.u('b2'), pg_temp.u('11'), now() - interval '5 minutes', now() + interval '1 hour', 'reserved');
select set_config('t.before', pg_temp.told(jsonb_build_object('reservation_id', pg_temp.u('31'))), true);
select is(pg_temp.tablet('977-b2', 'check_in', null, pg_temp.u('11'), now(), now() + interval '1 hour'),
  jsonb_build_object('action', 'check_in', 'reservation_id', pg_temp.u('31')), 'a check-in of a booking that exists: no word of waiting');
select is(pg_temp.told(jsonb_build_object('reservation_id', pg_temp.u('31'))), current_setting('t.before'),
  'and its event stays as it is');
select is((select status from public.reservations where id = pg_temp.u('31')), 'checked_in', 'the member is checked in');

select set_config('t.seat', pg_temp.tablet('977-b4', 'reserve', pg_temp.u('14'), null, pg_temp.at(9, 2), pg_temp.at(10, 2))::text, true);
select ok(not current_setting('t.seat')::jsonb ? 'pending', 'a seat reserved at the tablet: no word of waiting');
select is(pg_temp.told(current_setting('t.seat')::jsonb), 'reservation applied', 'a seat never waits');

-- the decision: a refusal gives the level back
select set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u('a1'), 'role', 'authenticated')::text, true);
do $$ begin
  perform public.respond_to_event(e.id, false) from public.events e
   where e.reservation_id = (current_setting('t.level')::jsonb ->> 'reservation_id')::uuid and e.status = 'pending';
end $$;
select is((select status from public.reservations where id = (current_setting('t.level')::jsonb ->> 'reservation_id')::uuid),
  'cancelled', 'a refused level is free again');

-- ── without the rule: only another business has one ──────────────────────────
delete from public.validation_policies where workspace_id = pg_temp.u('01') and event_type = 'space_reservation';
insert into public.validation_policies (workspace_id, event_type) values (pg_temp.u('02'), 'space_reservation')
on conflict do nothing;
select set_config('t.free', pg_temp.tablet('977-b4', 'reserve', null, pg_temp.u('21'), pg_temp.at(9, 3), pg_temp.at(10, 3))::text, true);
select ok(not current_setting('t.free')::jsonb ? 'pending', 'without the rule: no word of waiting');
select is(pg_temp.told(current_setting('t.free')::jsonb), 'reservation applied', 'the level is booked at once');
select is((select status from public.reservations where id = (current_setting('t.free')::jsonb ->> 'reservation_id')::uuid),
  'reserved', 'and held');

select * from finish();
rollback;
