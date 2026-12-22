-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A practitioner reserves a room (1267), the orders that race. Whoever takes a room or its place holds the same lock, so
-- two transactions come one after the other: two reservations of one time (one wins, the other names it), a reservation
-- against a class and a class against a reservation, a cancelling against a booking, an approval against a withdrawal,
-- the lapse of a request against its approval, a move
-- against the approval of the time it left. The table itself refuses an overlap whoever writes it. Sessions touching
-- inside a reservation are both kept. scripts/session_room_reservation_race.sh runs the real processes. Rolled back.
begin;
select plan(30);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009521' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text, p_client text default null) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', (jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')
    || case when p_client is null then '{}'::jsonb else jsonb_build_object('client_id', p_client) end)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the fields [k] (comma-separated) of an answer, or the refusal's code and the same fields of its detail
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then (select string_agg(coalesce(p::jsonb ->> n, '-'), ':' order by o)
                                       from unnest(string_to_array(k, ',')) with ordinality t(n, o))
              when p like 'ERR % {%' then split_part(p, ' ', 2) || (select string_agg(' ' || v.value, '' order by o)
                 from unnest(string_to_array('reason,' || k, ',')) with ordinality t(n, o),
                      lateral (select substr(p, position('{' in p))::jsonb ->> n as value) v where v.value is not null)
              else p end
$f$;
-- wall time [p_time] of the business, [p_day] days from today
create function pg_temp.at(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select ((now() at time zone 'Europe/Paris')::date + p_day + p_time::time) at time zone 'Europe/Paris'
$f$;
create function pg_temp.reserve(p_user int, p_req int, p_room int, p_purpose text, p_day int, p_from text, p_to text,
                                p_practitioner int default null, p_note text default null, p_client text default null)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_room), p_purpose, pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    case when p_practitioner is null then null else pg_temp.u(p_practitioner) end, p_note), p_client)
$f$;
-- the reservation the request [p_req] made
create function pg_temp.rid(p_req int) returns uuid language sql as $f$
  select (outcome ->> 'reservation_id')::uuid from public.session_requests where request_id = pg_temp.u(p_req)
$f$;
create function pg_temp.cancel(p_user int, p_req int, p_of int, p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.cancel_session_room_reservation_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of)), p_client)
$f$;
-- a session of [p_practitioner] in [p_room], its refusal's code and detail when the room refuses it
create function pg_temp.session(p_id int, p_practitioner int, p_room int, p_day int, p_from text, p_to text,
                                p_before int default 0, p_after int default 0, p_service int default 301)
returns text language plpgsql as $f$
declare d text;
begin
  insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                               buffer_before_minutes, buffer_after_minutes, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_service), pg_temp.u(p_practitioner), pg_temp.u(p_room),
          pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to), p_before, p_after,
          case when p_service = 302 then 1 else 6 end, 'single', 'scheduled');
  return 'made';
exception when others then
  get stacked diagnostics d = pg_exception_detail;
  return sqlstate || ' ' || d;
end $f$;
create function pg_temp.state_of(p_req int) returns text language sql as $f$
  select state || coalesce(' ' || state_reason, '') from public.session_room_reservations where id = pg_temp.rid(p_req)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rooms9521-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Rooms', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionRoomReservations": true}', '{"member": ["makeReservations", "reserveRooms"]}');
-- 201 the owner; 202 Emil and 203 Dalia practise; 204 Carl is a member who practises nothing; user 5 is a stranger
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 6, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 0, 60, 'appointment', 1, 'on_site');
insert into public.levels (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'Ground floor');
insert into public.offices (id, workspace_id, level_id, name, x, y, w, h) values
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(601), 'Studio A', 0, 0, 10, 10);
-- 401 the treatment room, open to own work; 402 Studio A, on its office, not open to own work; 403 the quiet room, open
-- to own work after an approval
insert into public.session_rooms (id, workspace_id, name, kind, capacity, place_kind, place_id, reserve_own_work, reserve_approval) values
  (pg_temp.u(401), pg_temp.u(101), 'Treatment room', 'treatment', 6, null, null, true, null),
  (pg_temp.u(402), pg_temp.u(101), 'Studio A', 'yoga', 12, 'office', pg_temp.u(602), null, null),
  (pg_temp.u(403), pg_temp.u(101), 'Quiet room', 'treatment', 6, null, null, true, 'own_work');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Emil', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Dalia', pg_temp.u(203));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 302]) s;

create function pg_temp.answer(p_req int, p_accept boolean) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.respond_to_event(e.id, %L)::text from public.events e where e.payload ->> %L = %L',
    p_accept, 'request_id', pg_temp.u(p_req)))
$f$;

-- ── two reservations of one time ──────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'business', 5, '09:00', '12:00'), 'state'), 'reserved', 'Emil comes first');
select is(pg_temp.f(pg_temp.reserve(3, 9002, 401, 'business', 5, '09:00', '12:00'), 'by,from,until'),
  'DKO17 room_taken reservation 09:00 12:00', 'Dalia, after him, is refused and told when the room is taken');
select is(pg_temp.f(pg_temp.reserve(1, 9003, 401, 'business', 5, '11:59', '12:30', 502), 'x'), 'DKO17 room_taken',
  'the owner overrides no reservation either');
select is((select count(*)::int from public.session_room_reservations where room_id = pg_temp.u(401)), 1, 'one reservation is made');
select is((select count(*)::int from public.session_requests where request_id in (pg_temp.u(9002), pg_temp.u(9003))), 0,
  'a refused request leaves no trace: its id can be sent again');
select throws_ok(format('insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at, occupied) values (%L, %L, %L, %L, %L, %L, %L)',
    pg_temp.u(101), pg_temp.u(401), pg_temp.u(502), 'business', pg_temp.at(5, '11:00'), pg_temp.at(5, '13:00'),
    tstzrange(pg_temp.at(5, '11:00'), pg_temp.at(5, '13:00'))), '23P01', null,
  'the table itself takes no overlap');
select is(pg_temp.f(pg_temp.reserve(3, 9004, 401, 'business', 5, '12:00', '13:00'), 'state') || '/'
          || pg_temp.f(pg_temp.reserve(3, 9005, 401, 'business', 5, '08:00', '09:00'), 'state'), 'reserved/reserved',
  'the touching times on both sides are free');

-- ── a reservation and a class ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.session(701, 501, 402, 6, '10:00', '11:00'), 'made', 'a class of Emil''s comes first');
select is(pg_temp.f(pg_temp.reserve(2, 9010, 402, 'business', 6, '09:00', '12:00'), 'by'), 'DKO17 room_taken class',
  'a reservation around it is refused, even his own');
update public.sessions set state = 'cancelled' where id = pg_temp.u(701);
select is(pg_temp.f(pg_temp.reserve(3, 9011, 402, 'business', 6, '09:00', '12:00'), 'state'), 'reserved',
  'with the class called off, Dalia reserves');
select throws_ok(format('update public.sessions set state = %L where id = %L', 'scheduled', pg_temp.u(701)), 'DKO15', null,
  'and the class does not come back over her reservation');

-- ── sessions touching inside a reservation ────────────────────────────────────────────────────────────────────────
select is(pg_temp.session(702, 502, 402, 6, '09:10', '09:50', 10, 10) || '/' || pg_temp.session(703, 502, 402, 6, '10:10', '10:50', 10, 10),
  'made/made', 'two sessions whose buffers touch are both given');
select is(pg_temp.session(704, 502, 402, 6, '10:55', '11:30', 0, 0), 'DKO02 practitioner_taken',
  'one meeting a sibling''s buffer is refused as before');
select throws_ok(format('update public.sessions set starts_at = %L, ends_at = %L where id = %L', pg_temp.at(6, '11:30'), pg_temp.at(6, '12:10'),
    pg_temp.u(703)), 'DKO15', null, 'and none is moved out over the end of the reservation');

-- ── a cancelling and a booking ────────────────────────────────────────────────────────────────────────────────────
do $$ begin
  perform set_config('t.booked', pg_temp.run_as(1, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(9020), pg_temp.u(702), pg_temp.u(204))), true);
end $$;
select is(pg_temp.f(current_setting('t.booked'), 'state'), 'booked', 'a booking comes first');
select is(pg_temp.f(pg_temp.cancel(3, 9021, 9011), 'people'), 'DKO17 people_booked 1', 'the cancelling after it is refused');
select is(pg_temp.state_of(9011), 'reserved', 'and leaves the reservation as it was');
update public.session_bookings set state = 'cancelled', cancelled_at = now() where session_id = pg_temp.u(702);
select is(pg_temp.f(pg_temp.cancel(3, 9022, 9011), 'state,sessions_left'), 'cancelled:2', 'the cancelling comes first');
select is(pg_temp.f(pg_temp.reserve(2, 9023, 402, 'business', 6, '10:00', '11:00'), 'by'), 'DKO17 room_taken class',
  'the sessions left hold the room themselves');

-- ── an approval, a withdrawal, a lapse ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9030, 403, 'own_work', 7, '09:00', '10:00'), 'state'), 'requested', 'Emil asks');
select is(pg_temp.f(pg_temp.cancel(2, 9031, 9030), 'state'), 'cancelled', 'and withdraws first');
select is(left(pg_temp.answer(9030, true), 3) || '/' || pg_temp.state_of(9030), 'ERR/cancelled cancelled',
  'the approval that comes after is refused and revives nothing');
select is(pg_temp.f(pg_temp.reserve(2, 9032, 403, 'own_work', 7, '09:00', '10:00'), 'state'), 'requested', 'he asks again');
update public.events set status = 'expired', decided_at = now() where payload ->> 'request_id' = pg_temp.u(9032)::text;
select is(pg_temp.state_of(9032), 'cancelled lapsed', 'unanswered, the request lapses');
select is(pg_temp.f(pg_temp.reserve(3, 9033, 403, 'business', 7, '09:00', '10:00'), 'state'), 'reserved', 'and the room is free');
select is(left(pg_temp.answer(9032, true), 3) || '/' || pg_temp.state_of(9032), 'ERR/cancelled lapsed', 'an approval after the lapse takes nothing back');

select is(pg_temp.f(pg_temp.reserve(2, 9040, 403, 'own_work', 8, '09:00', '10:00'), 'state') || '/'
          || pg_temp.f(pg_temp.run_as(2, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101),
               pg_temp.u(9041), pg_temp.rid(9040), pg_temp.at(8, '14:00'), pg_temp.at(8, '15:00'))), 'state'), 'requested/requested',
  'he asks for a morning and moves it to the afternoon');
select is(left(pg_temp.answer(9040, true), 3) || '/' || pg_temp.state_of(9040), 'ERR/requested', 'an approval of the morning decides nothing');
select unalike(pg_temp.answer(9041, true), 'ERR%', 'one of the afternoon does');
select is(pg_temp.state_of(9040), 'reserved', 'and the reservation stands');

select * from finish();
rollback;
