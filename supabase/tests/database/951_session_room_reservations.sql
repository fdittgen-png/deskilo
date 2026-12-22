-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A practitioner reserves a room (1262). A holder of reserveRooms reserves for themselves only, for the business or for
-- their own work, within the room's rules (open to own work and when, notice, how far ahead, shortest and longest);
-- whoever manages the services reserves for any practitioner, blocks a room for nobody, and is not bound by the rules.
-- A reservation takes the room from every class, appointment, reservation and booking of its place, half-open and with
-- the sessions' buffers; inside one held for the business its practitioner gives their own sessions, inside one for
-- their own work nobody does. An approval holds the room while it waits; accepted it stands, refused or unanswered it
-- frees the room. Cancelling is refused while people are booked, and too late for the practitioner. The same request id
-- answers again. Nobody writes the table directly; an assistant is refused; with the feature off nobody reserves, and
-- what is reserved still holds and can be cancelled. Rolled back.
begin;
select plan(82);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009511' || lpad(n::text, 4, '0'))::uuid;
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
  select pg_temp.run_as(p_user, format('select public.cancel_session_room_reservation_once(%L, %L, %L)::text',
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
  select state from public.session_room_reservations where id = pg_temp.rid(p_req)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rooms9511-' || n || '@example.test',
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

-- ── who reserves, for whom ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'for_practitioner', 5, '09:00', '12:00'), 'state,pending,practitioner_id'),
  'reserved:false:' || pg_temp.u(501), 'Emil reserves the treatment room for his own work, held for himself');
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'for_practitioner', 5, '09:00', '12:00'), 'replayed,reservation_id'),
  'true:' || pg_temp.rid(9001), 'the same request answers again with the same reservation');
select is(pg_temp.reserve(2, 9001, 401, 'for_practitioner', 5, '09:00', '13:00'), 'ERR DKO10',
  'the same request id with another end is refused');
select is(pg_temp.run_as(2, format('select public.session_request_outcome(%L, %L) ->> %L', pg_temp.u(101), pg_temp.u(9001), 'state'))
          || '/' || pg_temp.run_as(3, format('select public.session_request_outcome(%L, %L)::text', pg_temp.u(101), pg_temp.u(9001))),
  'reserved/null', 'a lost answer is read again by whoever sent it, and by nobody else');
select is(pg_temp.f(pg_temp.reserve(2, 9002, 401, 'for_business', 6, '09:00', '12:00', 502), 'x'), 'DKO17 not_own',
  'he reserves nothing for another practitioner');
select is(pg_temp.f(pg_temp.reserve(4, 9003, 401, 'for_business', 6, '09:00', '12:00'), 'x'), 'DKO17 not_own',
  'a member who practises nothing reserves nothing, even with the right');
select is(pg_temp.f(pg_temp.reserve(2, 9004, 401, 'not_bookable', 6, '09:00', '12:00'), 'x'), 'DKO17 purpose',
  'nor does he block a room');
select is(pg_temp.reserve(5, 9005, 401, 'for_business', 6, '09:00', '12:00'), 'ERR DKN01', 'a stranger is refused');
select is(pg_temp.reserve(2, 9006, 401, 'for_business', 6, '09:00', '12:00', null, null, 'assistant-1'), 'ERR DKN01',
  'an assistant is refused, for whoever it acts');
select is(pg_temp.f(pg_temp.reserve(1, 9007, 401, 'for_business', 6, '06:00', '23:30', 502, 'Workshop'), 'state,practitioner_id'),
  'reserved:' || pg_temp.u(502), 'the owner reserves for Dalia, not bound by the longest time');
select is(pg_temp.f(pg_temp.reserve(1, 9008, 402, 'not_bookable', 5, '06:00', '07:00', null, 'Cleaning'), 'state,practitioner_id'),
  'reserved:-', 'and blocks a room for the cleaning, for nobody');
select is(pg_temp.f(pg_temp.reserve(1, 9009, 402, 'not_bookable', 5, '07:00', '08:00', 501), 'x'), 'DKO17 purpose',
  'a blocked room is held for no practitioner');
select is(pg_temp.f(pg_temp.reserve(1, 9010, 499, 'for_business', 5, '07:00', '08:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9011, 402, 'for_business', 5, '07:00', '08:00', 599), 'x'),
  'DKO17 room_unknown/DKO17 practitioner_unknown', 'a room or a practitioner of no such id is refused');

-- ── the rules of a room ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9020, 402, 'for_practitioner', 7, '09:00', '12:00'), 'x'), 'DKO17 own_work_closed',
  'a room is not open to own work until the business opens it');
select is(pg_temp.f(pg_temp.reserve(2, 9021, 402, 'for_business', 7, '09:00', '12:00'), 'state'), 'reserved',
  'for the business it is reserved all the same');
select is(pg_temp.f(pg_temp.reserve(2, 9022, 401, 'for_practitioner', 7, '07:30', '09:00'), 'from,until'),
  'DKO17 hours 08:00 20:00', 'own work before the opening is refused, naming the times');
select is(pg_temp.f(pg_temp.reserve(2, 9023, 401, 'for_practitioner', 7, '19:00', '20:30'), 'from,until'),
  'DKO17 hours 08:00 20:00', 'and own work past the closing');
select is(pg_temp.f(pg_temp.reserve(2, 9024, 401, 'for_practitioner', 7, '19:00', '20:00'), 'state'), 'reserved',
  'until the closing itself it is reserved');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
            pg_temp.u(9025), pg_temp.u(402), 'for_business', now() + interval '119 minutes', now() + interval '179 minutes')), 'minutes'),
  'DKO17 too_late 120', 'less than two hours ahead is refused, naming the notice');
select is(pg_temp.f(pg_temp.reserve(2, 9026, 402, 'for_business', 62, '09:00', '10:00'), 'days'), 'DKO17 too_early 60',
  'further ahead than the business allows is refused, naming the days');
select is(pg_temp.f(pg_temp.reserve(2, 9027, 402, 'for_business', 8, '09:00', '09:29'), 'minutes') || '/'
          || pg_temp.f(pg_temp.reserve(2, 9028, 402, 'for_business', 8, '09:00', '17:01'), 'minutes'),
  'DKO17 too_short 30/DKO17 too_long 480', 'the shortest and the longest time are kept');
select is(pg_temp.f(pg_temp.reserve(1, 9029, 402, 'for_business', -1, '09:00', '10:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9030, 402, 'for_business', 8, '10:00', '10:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9031, 402, 'for_business', 8, '10:00', '11:00', 501, repeat('x', 201)), 'max'),
  'DKO17 past/DKO17 times/DKO17 note 200', 'a past time, no time and a long note are refused');

-- ── what already holds the room ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(3, 9040, 401, 'for_business', 5, '11:00', '13:00'), 'by,from,until'),
  'DKO17 room_taken reservation 09:00 12:00', 'a room reserved then is refused, naming what holds it and when');
select is(pg_temp.f(pg_temp.reserve(3, 9041, 401, 'for_business', 5, '12:00', '13:00'), 'state'), 'reserved',
  'from the very end of a reservation the room is free');
select is(pg_temp.session(701, 502, 402, 9, '14:15', '14:45', 15, 15), 'made', 'a class with its buffers, 14:00 to 15:00');
select is(pg_temp.f(pg_temp.reserve(2, 9042, 402, 'for_business', 9, '14:50', '16:00'), 'by,from,until'),
  'DKO17 room_taken class 14:00 15:00', 'a class holds the room with its buffers');
select is(pg_temp.f(pg_temp.reserve(2, 9043, 402, 'for_business', 9, '15:00', '16:00'), 'state') || '/'
          || pg_temp.f(pg_temp.reserve(2, 9044, 402, 'for_business', 9, '13:00', '14:00'), 'state'),
  'reserved/reserved', 'before the first buffer and after the last the room is free');
select is(pg_temp.session(702, 502, 402, 10, '10:00', '11:00', 0, 0, 302), 'made', 'an appointment at 10');
select is(pg_temp.f(pg_temp.reserve(2, 9045, 402, 'for_business', 10, '10:30', '12:00'), 'by,from,until'),
  'DKO17 room_taken appointment 10:00 11:00', 'an appointment holds the room');
insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at)
values (pg_temp.u(101), pg_temp.u(204), pg_temp.u(602), pg_temp.at(11, '09:00'), pg_temp.at(11, '12:00'));
select is(pg_temp.f(pg_temp.reserve(2, 9046, 402, 'for_business', 11, '11:00', '13:00'), 'by,from,until'),
  'DKO17 room_taken booking 09:00 12:00', 'a member''s booking of the room''s place holds it');
select is(pg_temp.f(pg_temp.reserve(2, 9047, 402, 'for_business', 11, '13:00', '15:00'), 'state'), 'reserved',
  'after the booking the room is free');
select throws_ok(format('insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at) values (%L, %L, %L, %L, %L)',
    pg_temp.u(101), pg_temp.u(204), pg_temp.u(602), pg_temp.at(11, '14:00'), pg_temp.at(11, '16:00')), 'DKK37', null,
  'nobody books the place of a reserved room');
select throws_ok(format('insert into public.reservations (workspace_id, member_id, level_id, starts_at, ends_at) values (%L, %L, %L, %L, %L)',
    pg_temp.u(101), pg_temp.u(204), pg_temp.u(601), pg_temp.at(11, '14:00'), pg_temp.at(11, '16:00')), 'DKK37', null,
  'nor the level above it');
select is(pg_temp.run_as(4, format('select string_agg(title || to_char(starts_at at time zone %L, %L), %L) from public.place_class_spans(%L, %L, %L)',
            'Europe/Paris', 'HH24:MI', ',', pg_temp.u(101), pg_temp.at(11, '12:30'), pg_temp.at(11, '20:00'))), '13:00',
  'a member sees the place taken, not for whom');

-- ── sessions and reservations ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.session(710, 502, 402, 7, '09:00', '10:00'), 'DKO15 room_reserved',
  'another practitioner gives no class in a room held for Emil');
select is(pg_temp.session(711, 501, 402, 7, '09:15', '09:45', 15, 15), 'made',
  'Emil gives his own class in it, its first buffer starting with the reservation');
select is(pg_temp.session(712, 501, 402, 7, '10:15', '10:45', 15, 15, 302), 'made',
  'and an appointment right after, the buffers touching');
select is(pg_temp.session(713, 501, 402, 7, '11:15', '11:55', 0, 15), 'DKO15 room_reserved',
  'a class whose last buffer runs past the reservation is refused');
select is(pg_temp.session(714, 501, 401, 5, '09:00', '10:00'), 'DKO15 room_reserved',
  'inside a reservation for his own work not even he gives a class');
select is(pg_temp.session(715, 501, 402, 5, '09:00', '10:00'), 'made',
  'elsewhere he is free at that time: own work takes the room and nothing else');
select is(pg_temp.session(716, 501, 402, 5, '06:30', '07:30'), 'DKO15 room_reserved', 'a blocked room holds no class');
select lives_ok(format('update public.sessions set practitioner_id = %L where id = %L', pg_temp.u(502), pg_temp.u(711)),
  'a substitute takes over a class already inside the reservation');
select is((select string_agg(to_char(t.starts_at at time zone 'Europe/Paris', 'HH24:MI'), ',' order by t.starts_at)
             from public.session_free_times_core(pg_temp.u(101), pg_temp.u(302), pg_temp.u(502),
                                                 (now() at time zone 'Europe/Paris')::date + 12) t), null,
  'Dalia, without hours, has no free time');
insert into public.session_practitioner_hours (workspace_id, practitioner_id, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(p), (now() at time zone 'Europe/Paris')::date + 12, '09:00', '10:00', true
  from unnest(array[501, 502]) p;
update public.session_rooms set retired_at = now() where id = pg_temp.u(403);
select is(pg_temp.f(pg_temp.reserve(1, 9050, 401, 'not_bookable', 12, '08:00', '12:00'), 'state') || '/'
          || pg_temp.f(pg_temp.reserve(2, 9051, 402, 'for_business', 12, '08:00', '12:00'), 'state'), 'reserved/reserved',
  'one room is blocked, the other held for Emil');
select is((select count(*) filter (where t.practitioner_id = pg_temp.u(501)) > 0 and count(*) filter (where t.practitioner_id = pg_temp.u(502)) = 0
             from public.session_free_times_core(pg_temp.u(101), pg_temp.u(302), null, (now() at time zone 'Europe/Paris')::date + 12) t), true,
  'an appointment is offered with Emil in his reservation, and not with Dalia');
update public.session_rooms set retired_at = null where id = pg_temp.u(403);

-- ── a weekly class meets a reservation ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(1, 9055, 403, 'for_business', 13, '17:30', '19:30', 501), 'state'), 'reserved',
  'the quiet room is held for Emil in thirteen days');
do $$ begin
  perform set_config('t.gen', pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L::jsonb)::text', pg_temp.u(101),
    jsonb_build_object('service_id', pg_temp.u(301), 'practitioner_id', pg_temp.u(502), 'room_id', pg_temp.u(403),
      'weekday', extract(isodow from (now() at time zone 'Europe/Paris')::date + 13)::int, 'starts_local', '18:00',
      'capacity', 6, 'valid_from', (now() at time zone 'Europe/Paris')::date + 1)::text)), true);
end $$;
select ok(current_setting('t.gen') like '%"room_reserved"%'
          and current_setting('t.gen') like '%' || ((now() at time zone 'Europe/Paris')::date + 13)::text || '%',
  'Dalia''s weekly class skips that week and says why');
select ok((select count(*) > 0 and count(*) filter (where starts_at = pg_temp.at(13, '18:00')) = 0 from public.sessions
            where room_id = pg_temp.u(403) and practitioner_id = pg_temp.u(502)), 'and is made for the other weeks');

-- ── the approval ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9060, 403, 'for_practitioner', 14, '09:00', '10:00'), 'state,pending'), 'requested:true',
  'own work in the quiet room waits for an approval');
select is(pg_temp.f(pg_temp.reserve(3, 9061, 403, 'for_business', 14, '09:30', '10:30'), 'by'), 'DKO17 room_taken reservation',
  'and holds the room meanwhile');
select is(pg_temp.f(pg_temp.reserve(2, 9062, 403, 'for_business', 14, '10:00', '11:00'), 'state'), 'reserved',
  'for the business the same room needs none');
select is((select status || ':' || action || ':' || subject_member_id || ':' || (payload ->> 'room') from public.events
            where type = 'session_room_reservation' and payload ->> 'request_id' = pg_temp.u(9060)::text),
  'pending:submitted:' || pg_temp.u(202) || ':Quiet room', 'the request waits in the validations, naming the room');
select unlike(pg_temp.run_as(1, format('select public.respond_to_event(e.id, true)::text from public.events e where e.payload ->> %L = %L',
            'request_id', pg_temp.u(9060))), 'ERR%', 'the owner accepts');
select is(pg_temp.state_of(9060), 'reserved', 'the reservation stands');
select is(pg_temp.f(pg_temp.reserve(2, 9063, 403, 'for_practitioner', 15, '09:00', '10:00'), 'state'), 'requested', 'he asks again');
select unlike(pg_temp.run_as(1, format('select public.respond_to_event(e.id, false)::text from public.events e where e.payload ->> %L = %L',
            'request_id', pg_temp.u(9063))), 'ERR%', 'the owner refuses');
select is(pg_temp.state_of(9063) || '/' || pg_temp.f(pg_temp.reserve(3, 9064, 403, 'for_business', 15, '09:00', '10:00'), 'state'),
  'declined/reserved', 'refused, the room is free again');
select is(pg_temp.f(pg_temp.reserve(2, 9065, 403, 'for_practitioner', 16, '09:00', '10:00'), 'state'), 'requested', 'a third request');
select is(pg_temp.f(pg_temp.cancel(2, 9066, 9065), 'state') || '/'
          || (select status from public.events where payload ->> 'request_id' = pg_temp.u(9065)::text), 'cancelled/expired',
  'withdrawn by him, nobody decides on it any more');

-- ── cancelling ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.cancel(3, 9070, 9001), 'x'), 'DKO17 unknown', 'another practitioner''s reservation is not hers to cancel');
select is(pg_temp.cancel(2, 9071, 9001, 'assistant-1'), 'ERR DKN01', 'an assistant cancels nothing');
select is(pg_temp.f(pg_temp.cancel(2, 9072, 9001), 'state,sessions_left,replayed'), 'cancelled:0:false', 'Emil cancels his own');
select is(pg_temp.f(pg_temp.cancel(2, 9072, 9001), 'state,replayed'), 'cancelled:true', 'the same request answers again');
select is(pg_temp.f(pg_temp.cancel(2, 9073, 9001), 'state'), 'DKO17 not_live cancelled', 'a cancelled one is not cancelled twice');
select is(pg_temp.f(pg_temp.reserve(3, 9074, 401, 'for_business', 5, '09:00', '12:00'), 'state'), 'reserved', 'the room is free again');
do $$ begin
  perform set_config('t.booked', pg_temp.run_as(1, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(9075), pg_temp.u(711), pg_temp.u(204))), true);
end $$;
select is(pg_temp.f(current_setting('t.booked'), 'state'), 'booked', 'Carl is booked in the class inside the reservation');
select is(pg_temp.f(pg_temp.cancel(1, 9076, 9021), 'people'), 'DKO17 people_booked 1',
  'a reservation with people booked is not cancelled, even by the owner, and says how many');
update public.session_bookings set state = 'cancelled', cancelled_at = now() where session_id = pg_temp.u(711);
select is(pg_temp.f(pg_temp.cancel(2, 9077, 9021), 'state,sessions_left'), 'cancelled:2',
  'without them it is, saying how many sessions stay');
select is((select count(*)::int from public.sessions where id in (pg_temp.u(711), pg_temp.u(712)) and state = 'scheduled'), 2,
  'and those stay on the timetable');
update public.session_rooms set reserve_cancel_hours = 720 where id = pg_temp.u(402);
select is(pg_temp.f(pg_temp.cancel(2, 9078, 9043), 'hours'), 'DKO17 cancel_closed 720',
  'too late for the practitioner, naming the hours');
select is(pg_temp.f(pg_temp.cancel(1, 9079, 9043), 'state'), 'cancelled', 'not for whoever manages the services');

-- ── reading ───────────────────────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.read(p_user int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select x::text from jsonb_array_elements(public.session_room_reservations_v1(%L, %L, %L)) x',
    pg_temp.u(101), pg_temp.at(6, '00:00'), pg_temp.at(6, '23:59')))
$f$;
select is(pg_temp.f(pg_temp.read(1), 'room,practitioner,note,mine'), 'Treatment room:Dalia:Workshop:false', 'the owner reads whom a room is held for');
select is(pg_temp.f(pg_temp.read(3), 'practitioner,note,mine'), 'Dalia:Workshop:true', 'Dalia reads her own');
select is(pg_temp.f(pg_temp.read(2), 'room,practitioner,note,purpose,mine'), 'Treatment room:-:-:-:false',
  'Emil reads that the room is taken, not for whom');
select is(pg_temp.read(5), 'ERR DKN01', 'a stranger reads nothing');
select is(pg_temp.run_as(2, format('select (o ->> %L) || %L || (o ->> %L) || %L || (o #>> %L) || %L || (o #>> %L) from (select public.session_room_reserve_options_v1(%L) o) q',
            'for_anyone', ':', 'practitioner_id', ':', '{rooms,0,rules,approval}', ':', '{rooms,1,rules,own_work}', pg_temp.u(101))),
  'false:' || pg_temp.u(501) || ':own_work:false', 'the options name his practitioner and each room''s own rules over the business''s');
select is(pg_temp.run_as(2, format('insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at) values (%L, %L, %L, %L, %L, %L) returning id::text',
            pg_temp.u(101), pg_temp.u(401), pg_temp.u(501), 'for_business', pg_temp.at(20, '09:00'), pg_temp.at(20, '10:00'))), 'ERR 42501',
  'nobody writes a reservation past the command');
select is(pg_temp.run_as(4, 'select count(*)::text from public.session_room_reservations'), '0', 'nor reads the table without the services'' right');

-- ── the feature and the right taken away ──────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionRoomReservations": false}' where id = pg_temp.u(101);
select is(pg_temp.reserve(2, 9080, 401, 'for_business', 21, '09:00', '10:00'), 'ERR DKN01', 'with the feature off nobody reserves');
select is(pg_temp.session(720, 502, 402, 11, '13:00', '14:00'), 'DKO15 room_reserved', 'what is reserved still holds its room');
select is(pg_temp.f(pg_temp.cancel(1, 9081, 9047), 'state'), 'cancelled', 'and can still be cancelled');
update public.workspaces set feature_flags = feature_flags || '{"sessionRoomReservations": true}',
       role_permissions = '{"member": ["makeReservations"]}' where id = pg_temp.u(101);
select is(pg_temp.reserve(2, 9082, 401, 'for_business', 21, '09:00', '10:00'), 'ERR DKN01', 'without the right a practitioner reserves nothing');

select * from finish();
rollback;
