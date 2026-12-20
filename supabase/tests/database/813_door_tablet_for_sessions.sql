-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The terminal without places: a studio with place booking off and the terminal on has its terminal (and the kiosk
-- children) effective, and its wall tablet checks a person in at the door with their badge; the same request answers
-- once more without acting; a revoked badge, a badge of somebody with nothing open, and a tablet whose account was
-- withdrawn are each refused with nothing changed. A business with places keeps its terminal as before, and with the
-- terminal switched off nothing of it is effective. The migration keeps each business's current terminal setting: one
-- with places off keeps its terminal off, even with a choice stored before; one with places on keeps it on. A revoked
-- kiosk device stays refused whatever the terminal says. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00005266' || lpad(n::text, 4, '0'))::uuid;
$$;
-- runs p_sql as user n and returns its text, or 'ERR <sqlstate> <reason>' for a refusal (the reason from the detail)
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
end;
$f$;
-- the door check-in of the studio (101) from user p_user's account
create function pg_temp.door(p_user int, p_req int, p_badge text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_check_in_door_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_badge))
$f$;
-- one key of a JSON answer, or the refusal text as it is
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k else p end
$f$;
create function pg_temp.state(p_booking int) returns text language sql as $f$
  select state || coalesce(':' || checked_in_via, '') from public.session_bookings where id = pg_temp.u(p_booking)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the studio's owner (1), two clients (2, 3), its wall tablet (4); a coworking business (102) with places
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'door5266-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Studio Door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "placeBooking": false, "kioskMode": true, "kioskEnrolment": true}'),
  (pg_temp.u(102), 'Coworking Door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"placeBooking": true, "kioskMode": true}');
-- three businesses as they stood before the migration: places off with no terminal flag (103), places on with the
-- terminal on (104), places off with a terminal choice stored while it hung under places (105)
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(103), 'Salon Before', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"placeBooking": false, "sessions": true}'),
  (pg_temp.u(104), 'Coworking Before', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"placeBooking": true, "kioskMode": true}'),
  (pg_temp.u(105), 'Studio Before', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"placeBooking": false, "sessions": true, "kioskMode": true}');
-- the studio's enrolled devices: one live, one revoked
insert into public.kiosk_devices (id, workspace_id, name, secret_hash, revoked_at) values
  (pg_temp.u(601), pg_temp.u(101), 'Door', encode(extensions.digest('SECRET-5266-LIVE', 'sha256'), 'hex'), null),
  (pg_temp.u(602), pg_temp.u(101), 'Old door', encode(extensions.digest('SECRET-5266-OLD', 'sha256'), 'hex'), now());
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, is_kiosk, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, false, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, true, 'active', '2026-01-01', '');
-- client 2 holds a live badge and an older revoked one; client 3 a live badge and no place booked
insert into public.member_badges (workspace_id, member_id, token_hash, revoked_at) values
  (pg_temp.u(101), pg_temp.u(202), public.badge_token_hash('BADGE-5266-202'), null),
  (pg_temp.u(101), pg_temp.u(202), public.badge_token_hash('BADGE-5266-202-OLD'), now()),
  (pg_temp.u(101), pg_temp.u(203), public.badge_token_hash('BADGE-5266-203'), null);
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 5, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values
  (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
-- a class that started ten minutes ago, relative to now: it is open for check-in at any hour the test runs
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
values
  (pg_temp.u(701), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401),
   date_trunc('minute', now()) - make_interval(mins => 10), date_trunc('minute', now()) + make_interval(mins => 50), 5, 'single', 'scheduled');
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, cancelled_at) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(701), pg_temp.u(202), 'booked', null);

-- ── the terminal is no longer under place booking ──
select is((select parent from public.feature_registry_entries where feature_key = 'kioskMode'), null,
          'the registry gives the terminal no parent');
select ok(public.feature_effective(pg_temp.u(101), 'kioskMode'), 'a studio with places off has its terminal');
select ok(public.feature_effective(pg_temp.u(101), 'kioskEnrolment'), 'and the kiosk children follow the terminal');
select ok(public.feature_effective(pg_temp.u(102), 'kioskMode'), 'a business with places keeps its terminal as before');

-- ── at the door of the studio ──
select is(pg_temp.door(4, 1001, 'BADGE-5266-202-OLD'), 'ERR DKO14 badge_unknown', 'a revoked badge is refused');
select is(pg_temp.state(801), 'booked', 'and nobody was checked in');
select is(pg_temp.door(4, 1002, 'BADGE-5266-203'), 'ERR DKO14 no_booking', 'a badge whose holder has nothing open now is refused');
select set_config('t.d', pg_temp.door(4, 1003, 'BADGE-5266-202'), false);
select is(pg_temp.f(current_setting('t.d'), 'member_id'), pg_temp.u(202)::text, 'the tablet checks in the holder of the live badge');
select is(pg_temp.state(801), 'attended:door', 'in the class under way, from the door');
select is(pg_temp.f(pg_temp.door(4, 1003, 'BADGE-5266-202'), 'replayed'), 'true',
          'the same request sent again after a lost answer answers without acting');

-- ── a withdrawn tablet ──
update public.members set status = 'exited' where id = pg_temp.u(204);
select is(pg_temp.door(4, 1004, 'BADGE-5266-202'), 'ERR DKN01', 'a tablet whose account was withdrawn checks nobody in');

-- ── the migration keeps each business's current terminal setting ──
-- the fixtures above were made after the migration ran, so its step is replayed on them, word for word, limited to
-- them: a business with places off gets an explicit terminal off, one with places on is not touched
update public.workspaces w
   set feature_flags = coalesce(w.feature_flags, '{}'::jsonb) || '{"kioskMode": false}'::jsonb
 where not public.feature_effective(w.id, 'placeBooking')
   and (coalesce(w.feature_flags, '{}'::jsonb) -> 'kioskMode') is distinct from 'false'::jsonb
   and w.id in (pg_temp.u(103), pg_temp.u(104), pg_temp.u(105));
select ok(not public.feature_effective(pg_temp.u(103), 'kioskMode'),
          'a business with places off and no terminal flag keeps its terminal off');
select ok(not public.feature_effective(pg_temp.u(105), 'kioskMode'),
          'a business with places off keeps its terminal off, though a choice was stored while it hung under places');
select ok(public.feature_effective(pg_temp.u(104), 'kioskMode')
          and (select feature_flags -> 'kioskMode' from public.workspaces where id = pg_temp.u(104)) = 'true'::jsonb,
          'a business with places on keeps its terminal on, its flag untouched');

-- ── the enrolled devices are checked one by one, whatever the terminal says ──
select is(public.kiosk_device_business(pg_temp.u(601), 'SECRET-5266-LIVE'), pg_temp.u(101),
          'a live enrolled device is the studio''s');
select is(public.kiosk_device_business(pg_temp.u(602), 'SECRET-5266-OLD'), null,
          'a revoked device stays refused with the terminal on');

-- ── the terminal switched off ──
update public.workspaces set feature_flags = feature_flags || '{"kioskMode": false}' where id = pg_temp.u(101);
select ok(not public.feature_effective(pg_temp.u(101), 'kioskMode'), 'switched off, the terminal is not effective');
select ok(not public.feature_effective(pg_temp.u(101), 'kioskEnrolment'), 'nor are its children');

select * from finish();
rollback;
