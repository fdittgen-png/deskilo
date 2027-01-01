-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The roster of a session says who waits for a place (1593): whoever a freed one is held for comes first, with the time until which,
-- then the line in its order. Somebody without the right to the roster, another business and an assistant read nothing; a class
-- nobody waits for says an empty list, and the people with a place stay as they were. Rolled back.
begin;
select plan(8);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00001593' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.roster(n int, p_session int, p_assistant boolean default false) returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_assistant then '{"client_id": "claude-test"}'::jsonb else '{}'::jsonb end)::text, true);
  execute 'set local role authenticated';
  begin
    v := public.session_roster_v1(pg_temp.u(101), pg_temp.u(p_session))::text;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- who waits in [p_session], as the owner reads it: the name, the number in the line and the end of an offer
create function pg_temp.waits(p_session int) returns text language sql as $f$
  select coalesce(string_agg((w ->> 'person') || ':' || coalesce(w ->> 'position', '-') || ':'
           || coalesce(to_char((w ->> 'offered_until')::timestamptz at time zone 'UTC', 'HH24:MI'), '-'), ' ' order by o), 'nobody')
    from jsonb_array_elements(pg_temp.roster(1, p_session)::jsonb -> 'waiting') with ordinality x(w, o)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- the owner (1), a member (2), the owner of another business (3); five clients without an account
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'waits1593-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Waiting', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "sessions": true}', '{"member": ["makeReservations"]}'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(3), '{"services": true, "sessions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at, managed_name) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01', ''),
  (pg_temp.u(203), pg_temp.u(102), pg_temp.u(3), true, true, 'active', '2026-01-01', ''),
  (pg_temp.u(211), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Ada'),
  (pg_temp.u(212), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Ben'),
  (pg_temp.u(213), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Cleo'),
  (pg_temp.u(214), pg_temp.u(101), null, false, false, 'active', '2026-01-01', 'Dan');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id) values (pg_temp.u(101), pg_temp.u(501), pg_temp.u(301));
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(700 + n), pg_temp.u(101), pg_temp.u(301), pg_temp.u(501), pg_temp.u(401), date_trunc('day', now()) + make_interval(days => 1 + n, hours => 10),
       date_trunc('day', now()) + make_interval(days => 1 + n, hours => 11), 1, 'single', 'scheduled' from generate_series(1, 2) n;
insert into public.session_bookings (id, workspace_id, session_id, member_id, state, waiting_position, offered_until, cancelled_at) values
  (pg_temp.u(801), pg_temp.u(101), pg_temp.u(701), pg_temp.u(214), 'booked', null, null, null),
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(701), pg_temp.u(211), 'waiting', 2, null, null),
  (pg_temp.u(803), pg_temp.u(101), pg_temp.u(701), pg_temp.u(212), 'waiting', 1, null, null),
  (pg_temp.u(804), pg_temp.u(101), pg_temp.u(701), pg_temp.u(213), 'offered', null, '2031-01-02 17:30+00', null),
  (pg_temp.u(805), pg_temp.u(101), pg_temp.u(702), pg_temp.u(211), 'cancelled', null, null, now());

select is(pg_temp.waits(701), 'Cleo:-:17:30 Ben:1:- Ada:2:-', 'whoever a freed place is held for comes first, then the line in its order');
select is(pg_temp.waits(702), 'nobody', 'a class nobody waits for says an empty list; who gave up does not wait');
select is(pg_temp.roster(1, 701)::jsonb #>> '{places,0,person}', 'Dan', 'the people with a place stay as they were');
select is(jsonb_array_length(pg_temp.roster(1, 701)::jsonb -> 'places'), 1, 'and nobody who waits is counted among them');
select is(pg_temp.roster(2, 701), 'ERR DKN01', 'a member without the right to the roster reads nothing');
select is(pg_temp.roster(3, 701), 'ERR DKN01', 'the owner of another business reads nothing');
select is(pg_temp.roster(1, 701, true), 'ERR DKN01', 'an assistant reads nothing by this way');
select is(pg_temp.roster(1, 799), 'ERR DKO14', 'a class that does not exist is refused as before');

select * from finish();
rollback;
