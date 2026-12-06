-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #3635 (studio S6): checking a person in to a session. Staff holding the right check a booked place in from the roster;
-- the person checks in on their own booking inside the business's window; an enrolled tablet checks in the person whose
-- badge it read, in the session open for check-in now. A request answers once. Too early, after the close, a place not
-- booked, another person's booking, a badge nobody holds, a caller without the right (a practitioner linked to an
-- account included) and the sessions switched off are each refused with nothing changed. Staff mark who did not come
-- after the start and bring them back. Only a holder of the right reads a roster and a day. Rolled back.
begin;
select plan(36);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00003635' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (nullif(d, '')::jsonb ->> 'reason'), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.check_in(p_user int, p_req int, p_booking int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_check_in_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_booking)))
$f$;
create function pg_temp.me(p_user int, p_req int, p_booking int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_check_in_me_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_booking)))
$f$;
create function pg_temp.door(p_user int, p_req int, p_badge text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_check_in_door_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_badge))
$f$;
create function pg_temp.mark(p_user int, p_req int, p_booking int, p_came boolean) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_mark_attendance_v1(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_booking), p_came))
$f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create function pg_temp.state(p_booking int) returns text language sql as $f$
  select state || coalesce(':' || checked_in_via, '') from public.session_bookings where id = pg_temp.u(p_booking)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the owner (1), three members (2, 3, 6), an enrolled tablet (4), a practitioner's own account (5), a local customer
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'checkin3635-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Check-in', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true}', '{"member": ["makeReservations"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, is_kiosk, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, false, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, true, 'active', '2026-01-01', ''),
  (pg_temp.u(205), pg_temp.u(101), pg_temp.u(5), false, false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(206), pg_temp.u(101), null, false, false, false, 'active', '2026-01-01', 'Chloé Local');
insert into public.member_badges (workspace_id, member_id, token_hash) values
  (pg_temp.u(101), pg_temp.u(206), public.badge_token_hash('BADGE-3635-206'));
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
-- the practitioner is linked to member 5's account: that grants no right
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(205));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- running now (701), in three hours (702), ended two hours ago and not yet closed by the job (703)
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(mins => 10), date_trunc('minute', now()) + make_interval(mins => 50), 5, 'single', 'scheduled'),
  (pg_temp.u(702), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) + make_interval(hours => 3), date_trunc('minute', now()) + make_interval(hours => 4), 5, 'single', 'scheduled'),
  (pg_temp.u(703), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(hours => 3), date_trunc('minute', now()) - make_interval(hours => 2), 5, 'single', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, cancelled_at) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(701), pg_temp.u(202), 'booked', null),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(701), pg_temp.u(203), 'booked', null),
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(701), pg_temp.u(206), 'booked', null),
  (pg_temp.u(804), pg_temp.u(101), pg_temp.u(702), pg_temp.u(202), 'booked', null),
  (pg_temp.u(805), pg_temp.u(101), pg_temp.u(703), pg_temp.u(202), 'booked', null),
  (pg_temp.u(806), pg_temp.u(101), pg_temp.u(701), pg_temp.u(205), 'cancelled', now());

-- ── who reads a roster ──
select is(pg_temp.run_as(5, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(701))),
          'ERR DKN01', 'a practitioner linked to an account reads no roster without the right');
select is(pg_temp.run_as(2, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(701))),
          'ERR DKN01', 'a member reads no roster');
select set_config('t.r', pg_temp.run_as(1, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(701))), false);
select is(jsonb_array_length(current_setting('t.r')::jsonb -> 'places'), 3, 'the owner reads the three booked places, not the cancelled one');
select ok((current_setting('t.r')::jsonb -> 'places') @> '[{"person": "Chloé Local", "state": "booked"}]'::jsonb,
          'a local customer is on the roster under the name the business keeps');
select is(pg_temp.run_as(1, format('select jsonb_array_length(public.session_my_day_v1(%L, %L, %L, false))::text', pg_temp.u(101),
          now() - make_interval(hours => 6), now() + make_interval(hours => 6))), '3', 'the day lists the three sessions of the span');
select is(pg_temp.run_as(1, format('select jsonb_array_length(public.session_my_day_v1(%L, %L, %L))::text', pg_temp.u(101),
          now() - make_interval(hours => 6), now() + make_interval(hours => 6))), '0', 'the owner gives none of them: their own day is empty');
select is(pg_temp.run_as(1, format('select public.session_my_day_v1(%L, %L, %L)::text', pg_temp.u(101),
          now(), now() + make_interval(days => 15))), 'ERR DKO14 span', 'a day list covers at most fourteen days');

-- ── from the roster ──
select is(pg_temp.check_in(2, 1001, 801), 'ERR DKN01', 'a member checks nobody in');
select is(pg_temp.check_in(5, 1002, 801), 'ERR DKN01', 'nor does the practitioner''s own account without the right');
select is(pg_temp.state(801), 'booked', 'and nothing changed');
select set_config('t.c1', pg_temp.check_in(1, 1003, 801), false);
select is(pg_temp.f(current_setting('t.c1'), 'state'), 'attended', 'the owner checks a booked place in');
select is(pg_temp.state(801), 'attended:roster', 'the booking keeps how it was checked in');
select is((select checked_in_by from public.session_bookings where id = pg_temp.u(801)), pg_temp.u(201), 'and by whom');
select is(pg_temp.f(pg_temp.check_in(1, 1003, 801), 'replayed'), 'true', 'the same request answers once more without acting');
select is(pg_temp.check_in(1, 1003, 802), 'ERR DKO10', 'the same request id for another booking is refused');
select is(pg_temp.f(pg_temp.check_in(1, 1004, 801), 'state'), 'attended', 'a place already attended answers as it is');
select is(pg_temp.check_in(1, 1005, 804), 'ERR DKO14 too_early', 'three hours before the start is too early');
select is(pg_temp.check_in(1, 1006, 805), 'ERR DKO14 closed', 'after the close it is too late');
select is(pg_temp.check_in(1, 1007, 806), 'ERR DKO14 not_booked', 'a cancelled place is not checked in');
select is(pg_temp.check_in(1, 1008, 999), 'ERR DKO14 unknown', 'nor a booking that does not exist');

-- ── from Me ──
select is(pg_temp.me(2, 1011, 802), 'ERR DKO14 unknown', 'a person checks in on their own booking only');
select is(pg_temp.f(pg_temp.me(3, 1012, 802), 'state'), 'attended', 'the person checks themselves in near the start');
select is(pg_temp.state(802), 'attended:me', 'from Me');
select is(pg_temp.me(2, 1013, 804), 'ERR DKO14 too_early', 'not three hours ahead');
select is(pg_temp.me(2, 1015, 805), 'ERR DKO14 closed', 'nor after the session is over');
update public.session_bookings set state = 'no_show', cancelled_at = null where id = pg_temp.u(806);
select is(pg_temp.me(5, 1016, 806), 'ERR DKO14 marked_absent', 'a person never undoes a place staff marked as not come');
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u(101), 'sessions.self_check_in_minutes', '0'::jsonb);
select is(pg_temp.me(2, 1014, 801), 'ERR DKO14 not_from_me', 'a business that checks people in at the door turns it off');

-- ── at the door ──
select is(pg_temp.door(1, 1021, 'BADGE-3635-206'), 'ERR DKN01', 'only an enrolled tablet checks a badge in');
select is(pg_temp.door(4, 1022, 'NOBODY'), 'ERR DKO14 badge_unknown', 'a badge nobody holds is refused');
select set_config('t.d', pg_temp.door(4, 1023, 'BADGE-3635-206'), false);
select is(pg_temp.f(current_setting('t.d'), 'member_id'), pg_temp.u(206)::text, 'the tablet checks in the person whose badge it read');
select is(pg_temp.state(803), 'attended:door', 'in the session running now');

-- ── who did not come ──
select is(pg_temp.mark(2, 1031, 801, false), 'ERR DKN01', 'a member marks nobody');
select is(pg_temp.f(pg_temp.mark(1, 1032, 801, false), 'state'), 'no_show', 'staff mark a checked-in person as not come');
select is(pg_temp.f(pg_temp.mark(1, 1033, 801, true), 'state'), 'booked', 'and bring them back');
select is(pg_temp.mark(1, 1034, 804, false), 'ERR DKO14 too_early', 'nobody is marked absent before the start');

-- ── the sessions switched off ──
update public.workspaces set feature_flags = feature_flags - 'sessions' || '{"sessions": false}' where id = pg_temp.u(101);
select is(pg_temp.check_in(1, 1041, 801), 'ERR DKN01', 'with the sessions off nothing is checked in');

select * from finish();
rollback;
