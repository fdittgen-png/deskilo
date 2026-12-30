-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A practitioner reserves a room (1267). A holder of reserveRooms reserves for themselves only, for the business or for
-- their own work, within the room's rules (open to own work and when, notice, how far ahead, shortest and longest);
-- whoever manages the services reserves for any practitioner, blocks a room for nobody, and is not bound by the rules.
-- A reservation takes the room from every class, appointment, reservation and booking of its place, half-open and with
-- buffers of its own; inside one held for the business its practitioner gives their own sessions, inside one for their
-- own work nobody does. The hours are wall times on the days the clocks change. An approval holds the room while it
-- waits; accepted it stands, refused or unanswered it frees the room.
-- Whoever asks for it, by reserving or by moving, does not decide it, and whom the room is for reads the decision. Moving is judged like reserving, and moving and
-- cancelling are refused while people are booked, and too late for the practitioner. The same request id answers again.
-- Nobody writes the table directly; whoever may only see the room reads that it is taken, not for whom. An assistant is
-- refused the commands and reserves for its person through reserve_room, once the person confirmed it. With the feature
-- off nobody reserves, and what is reserved still holds and can be cancelled. For a time asked about, each room says
-- whether it is free, or why not in the words a reservation would meet. Whoever only issues invoices reads the rooms hired, with
-- the state of the hire and no more. Rolled back.
begin;
select plan(154);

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
-- as reserve, with instants and buffers
create function pg_temp.reserve_at(p_user int, p_req int, p_room int, p_purpose text, p_from timestamptz, p_to timestamptz,
                                   p_before int default 0, p_after int default 0) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L, null, null, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.u(p_room), p_purpose, p_from, p_to, p_before, p_after))
$f$;
create function pg_temp.move(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text, p_room int default null,
                             p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    pg_temp.u(p_room)), p_client)
$f$;
-- the last Sunday of a month of next year, when the clocks change, and a wall time of it
create function pg_temp.clocks(p_month int, p_time text) returns timestamptz language sql stable as $f$
  select (d - extract(dow from d)::int + p_time::time) at time zone 'Europe/Paris'
    from (select make_date(extract(year from now())::int + 1, p_month, 31) as d) x
$f$;
-- What a statement asks of a request it makes itself is read by a volatile function: the statement's own snapshot is
-- older than what it wrote.
-- how long the reservation of request [p_req] lasts, and how the approvals asked under that id stand
create function pg_temp.lasts(p_req int) returns interval language sql as $f$
  select ends_at - starts_at from public.session_room_reservations where id = pg_temp.rid(p_req)
$f$;
create function pg_temp.asked(p_req int) returns text language sql as $f$
  select coalesce(string_agg(status, ',' order by status), 'none') from public.events where payload ->> 'request_id' = pg_temp.u(p_req)::text
$f$;
-- when the reservation of request [p_req] holds its room: number of the room, day from today and wall times
create function pg_temp.held(p_req int) returns text language sql as $f$
  select r.name || ' ' || ((x.starts_at at time zone 'Europe/Paris')::date - (now() at time zone 'Europe/Paris')::date)
         || ' ' || to_char(x.starts_at at time zone 'Europe/Paris', 'HH24:MI') || '-' || to_char(x.ends_at at time zone 'Europe/Paris', 'HH24:MI')
    from public.session_room_reservations x join public.session_rooms r on r.id = x.room_id where x.id = pg_temp.rid(p_req)
$f$;
create function pg_temp.act_as(n int, p_client text default null) returns void language plpgsql as $f$
begin
  perform set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')), 'client_id', p_client))::text, true);
end $f$;
-- the assistant of person [p_who] asks for room [p_room]: status:reason, and the fields [k] of the answer
create function pg_temp.ask(p_who int, p_req int, p_room text, p_purpose text, p_day int, p_from text, p_to text, k text default null)
returns text language plpgsql as $f$
declare v jsonb;
begin
  perform pg_temp.act_as(p_who, 'claude-test');
  v := public.mcp_execute_v1(public.installation_id(), pg_temp.u(101), 'reserve_room', jsonb_build_object(
    'workspace_id', pg_temp.u(101), 'room', p_room, 'purpose', p_purpose, 'starts_at', pg_temp.at(p_day, p_from),
    'ends_at', pg_temp.at(p_day, p_to)), pg_temp.u(p_req));
  perform set_config('request.jwt.claims', '', true);
  return (v ->> 'status') || ':' || coalesce(v #>> '{data,reason}', v #>> '{error,code}', '')
         || case when k is null then '' else ' ' || pg_temp.f((v -> 'data')::text, k) end;
end $f$;
-- person [p_who] confirms in the app what their assistant asked under request [p_req]
create function pg_temp.confirm(p_who int, p_req int) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.act_as(p_who);
  v := public.mcp_confirm_action((select c.id from public.mcp_action_confirmations c where c.request_id = pg_temp.u(p_req)), true) ->> 'status';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- person [p_who] answers the approval asked under request [p_req], and what they read of its decision
create function pg_temp.answer(p_who int, p_req int, p_accept boolean) returns text language sql as $f$
  select pg_temp.run_as(p_who, format('select public.respond_to_event(%L, %L)::text',
    (select e.id from public.events e where e.payload ->> 'request_id' = pg_temp.u(p_req)::text), p_accept))
$f$;
create function pg_temp.outcome(p_who int, p_req int) returns text language sql as $f$
  select pg_temp.run_as(p_who, format('select max(e.status) from public.events e where e.payload ->> %L = %L', 'request_id', pg_temp.u(p_req)))
$f$;
create function pg_temp.state_of(p_req int) returns text language sql as $f$
  select state || coalesce(' ' || state_reason, '') from public.session_room_reservations where id = pg_temp.rid(p_req)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'rooms9511-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Rooms', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod',
   '{"mcpAccess": true, "services": true, "sessions": true, "sessionRoomReservations": true}', '{"member": ["makeReservations", "reserveRooms"]}');
-- 201 the owner; 202 Emil and 203 Dalia practise; 204 Carl is a member who practises nothing; user 5 is a stranger;
-- 206 Ada, an administrator, validates beside the owner
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 6), 'active', '2026-01-01' from unnest(array[1, 2, 3, 4, 6]) n;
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
-- 404 the loft, reserved up to two years ahead and for three hours at most
insert into public.session_rooms (id, workspace_id, name, kind, capacity, reserve_own_work, reserve_ahead_days, reserve_max_minutes) values
  (pg_temp.u(404), pg_temp.u(101), 'Zinc loft', 'loft', 6, true, 730, 180);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(501), pg_temp.u(101), 'Emil', pg_temp.u(202)), (pg_temp.u(502), pg_temp.u(101), 'Dalia', pg_temp.u(203));
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 302]) s;

-- ── who reserves, for whom ────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'own_work', 5, '09:00', '12:00'), 'state,pending,practitioner_id'),
  'reserved:false:' || pg_temp.u(501), 'Emil reserves the treatment room for his own work, held for himself');
select is(pg_temp.f(pg_temp.reserve(2, 9001, 401, 'own_work', 5, '09:00', '12:00'), 'replayed,reservation_id'),
  'true:' || pg_temp.rid(9001), 'the same request answers again with the same reservation');
select is(pg_temp.reserve(2, 9001, 401, 'own_work', 5, '09:00', '13:00'), 'ERR DKO10',
  'the same request id with another end is refused');
select is(pg_temp.run_as(2, format('select public.session_request_outcome(%L, %L) ->> %L', pg_temp.u(101), pg_temp.u(9001), 'state'))
          || '/' || pg_temp.run_as(3, format('select public.session_request_outcome(%L, %L)::text', pg_temp.u(101), pg_temp.u(9001))),
  'reserved/null', 'a lost answer is read again by whoever sent it, and by nobody else');
select is(pg_temp.f(pg_temp.reserve(2, 9002, 401, 'business', 6, '09:00', '12:00', 502), 'x'), 'DKO17 not_own',
  'he reserves nothing for another practitioner');
select is(pg_temp.f(pg_temp.reserve(4, 9003, 401, 'business', 6, '09:00', '12:00'), 'x'), 'DKO17 not_own',
  'a member who practises nothing reserves nothing, even with the right');
select is(pg_temp.f(pg_temp.reserve(2, 9004, 401, 'not_bookable', 6, '09:00', '12:00'), 'x'), 'DKO17 purpose',
  'nor does he block a room');
select is(pg_temp.reserve(5, 9005, 401, 'business', 6, '09:00', '12:00'), 'ERR DKN01', 'a stranger is refused');
select is(pg_temp.reserve(2, 9006, 401, 'business', 6, '09:00', '12:00', null, null, 'assistant-1'), 'ERR DKN01',
  'an assistant is refused, for whoever it acts');
select is(pg_temp.f(pg_temp.reserve(1, 9007, 401, 'business', 6, '06:00', '23:30', 502, 'Workshop'), 'state,practitioner_id'),
  'reserved:' || pg_temp.u(502), 'the owner reserves for Dalia, not bound by the longest time');
select is(pg_temp.f(pg_temp.reserve(1, 9008, 402, 'not_bookable', 5, '06:00', '07:00', null, 'Cleaning'), 'state,practitioner_id'),
  'reserved:-', 'and blocks a room for the cleaning, for nobody');
select is(pg_temp.f(pg_temp.reserve(1, 9009, 402, 'not_bookable', 5, '07:00', '08:00', 501), 'x'), 'DKO17 purpose',
  'a blocked room is held for no practitioner');
select is(pg_temp.f(pg_temp.reserve(1, 9010, 499, 'business', 5, '07:00', '08:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9011, 402, 'business', 5, '07:00', '08:00', 599), 'x'),
  'DKO17 room_unknown/DKO17 practitioner_unknown', 'a room or a practitioner of no such id is refused');

-- ── the rules of a room ───────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9020, 402, 'own_work', 7, '09:00', '12:00'), 'x'), 'DKO17 own_work_closed',
  'a room is not open to own work until the business opens it');
select is(pg_temp.f(pg_temp.reserve(2, 9021, 402, 'business', 7, '09:00', '12:00'), 'state'), 'reserved',
  'for the business it is reserved all the same');
select is(pg_temp.f(pg_temp.reserve(2, 9022, 401, 'own_work', 7, '07:30', '09:00'), 'from,until'),
  'DKO17 hours 08:00 20:00', 'own work before the opening is refused, naming the times');
select is(pg_temp.f(pg_temp.reserve(2, 9023, 401, 'own_work', 7, '19:00', '20:30'), 'from,until'),
  'DKO17 hours 08:00 20:00', 'and own work past the closing');
select is(pg_temp.f(pg_temp.reserve(2, 9024, 401, 'own_work', 7, '19:00', '20:00'), 'state'), 'reserved',
  'until the closing itself it is reserved');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.reserve_session_room_once(%L, %L, %L, %L, %L, %L)::text', pg_temp.u(101),
            pg_temp.u(9025), pg_temp.u(402), 'business', now() + interval '119 minutes', now() + interval '179 minutes')), 'minutes'),
  'DKO17 too_late 120', 'less than two hours ahead is refused, naming the notice');
select is(pg_temp.f(pg_temp.reserve(2, 9026, 402, 'business', 62, '09:00', '10:00'), 'days'), 'DKO17 too_early 60',
  'further ahead than the business allows is refused, naming the days');
select is(pg_temp.f(pg_temp.reserve(2, 9027, 402, 'business', 8, '09:00', '09:29'), 'minutes') || '/'
          || pg_temp.f(pg_temp.reserve(2, 9028, 402, 'business', 8, '09:00', '17:01'), 'minutes'),
  'DKO17 too_short 30/DKO17 too_long 480', 'the shortest and the longest time are kept');
select is(pg_temp.f(pg_temp.reserve(1, 9029, 402, 'business', -1, '09:00', '10:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9030, 402, 'business', 8, '10:00', '10:00', 501), 'x') || '/'
          || pg_temp.f(pg_temp.reserve(1, 9031, 402, 'business', 8, '10:00', '11:00', 501, repeat('x', 201)), 'max'),
  'DKO17 past/DKO17 times/DKO17 note 200', 'a past time, no time and a long note are refused');

-- ── what already holds the room ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(3, 9040, 401, 'business', 5, '11:00', '13:00'), 'by,from,until'),
  'DKO17 room_taken reservation 09:00 12:00', 'a room reserved then is refused, naming what holds it and when');
select is(pg_temp.f(pg_temp.reserve(3, 9041, 401, 'business', 5, '12:00', '13:00'), 'state'), 'reserved',
  'from the very end of a reservation the room is free');
select is(pg_temp.session(701, 502, 402, 9, '14:15', '14:45', 15, 15), 'made', 'a class with its buffers, 14:00 to 15:00');
select is(pg_temp.f(pg_temp.reserve(2, 9042, 402, 'business', 9, '14:50', '16:00'), 'by,from,until'),
  'DKO17 room_taken class 14:00 15:00', 'a class holds the room with its buffers');
select is(pg_temp.f(pg_temp.reserve(2, 9043, 402, 'business', 9, '15:00', '16:00'), 'state') || '/'
          || pg_temp.f(pg_temp.reserve(2, 9044, 402, 'business', 9, '13:00', '14:00'), 'state'),
  'reserved/reserved', 'before the first buffer and after the last the room is free');
select is(pg_temp.session(702, 502, 402, 10, '10:00', '11:00', 0, 0, 302), 'made', 'an appointment at 10');
select is(pg_temp.f(pg_temp.reserve(2, 9045, 402, 'business', 10, '10:30', '12:00'), 'by,from,until'),
  'DKO17 room_taken appointment 10:00 11:00', 'an appointment holds the room');
insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at)
values (pg_temp.u(101), pg_temp.u(204), pg_temp.u(602), pg_temp.at(11, '09:00'), pg_temp.at(11, '12:00'));
select is(pg_temp.f(pg_temp.reserve(2, 9046, 402, 'business', 11, '11:00', '13:00'), 'by,from,until'),
  'DKO17 room_taken booking 09:00 12:00', 'a member''s booking of the room''s place holds it');
select is(pg_temp.f(pg_temp.reserve(2, 9047, 402, 'business', 11, '13:00', '15:00'), 'state'), 'reserved',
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

-- ── a reservation's own buffers ───────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve_at(2, 9100, 402, 'business', pg_temp.at(17, '10:00'), pg_temp.at(17, '11:00'), 15, 15),
                    'state,buffer_before_minutes,buffer_after_minutes'), 'reserved:15:15', 'Emil keeps a quarter of an hour before and after');
select is(pg_temp.f(pg_temp.reserve(3, 9101, 402, 'business', 17, '11:00', '12:00'), 'by,from,until'),
  'DKO17 room_taken reservation 09:45 11:15', 'they hold the room too, and the refusal names them');
select is(pg_temp.f(pg_temp.reserve(3, 9102, 402, 'business', 17, '11:15', '12:00'), 'state'), 'reserved', 'after them the room is free');
select is(pg_temp.session(730, 501, 402, 17, '10:00', '11:00', 15, 15), 'made', 'his class fills the time between his buffers');
select is(pg_temp.f(pg_temp.reserve_at(2, 9103, 401, 'own_work', pg_temp.at(17, '08:00'), pg_temp.at(17, '09:00'), 15, 0), 'from'),
  'DKO17 hours 08:00', 'a buffer keeps the room''s hours as well');
select is(pg_temp.f(pg_temp.reserve_at(2, 9104, 402, 'business', pg_temp.at(17, '12:00'), pg_temp.at(17, '19:30'), 15, 30), 'minutes') || '/'
          || pg_temp.f(pg_temp.reserve_at(2, 9105, 402, 'business', pg_temp.at(17, '12:00'), pg_temp.at(17, '13:00'), 241, 0), 'x'),
  'DKO17 too_long 480/DKO17 shape', 'and the longest time, and lasts at most four hours');

-- ── the days the clocks change, and a room closed ─────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve_at(2, 9110, 404, 'own_work', pg_temp.clocks(10, '08:00'), pg_temp.clocks(10, '10:00')), 'state') || '/'
          || pg_temp.f(pg_temp.reserve_at(2, 9111, 404, 'own_work', pg_temp.clocks(10, '07:30'), pg_temp.clocks(10, '08:00')), 'from'),
  'reserved/DKO17 hours 08:00', 'on the day the clocks go back the room still opens at eight by the wall');
select is(pg_temp.f(pg_temp.reserve_at(2, 9112, 404, 'business', pg_temp.clocks(10, '01:00'), pg_temp.clocks(10, '04:00')), 'minutes'),
  'DKO17 too_long 180', 'one to four lasts four hours that night, more than the longest time');
select is(pg_temp.f(pg_temp.reserve_at(2, 9113, 404, 'business', pg_temp.clocks(3, '01:00'), pg_temp.clocks(3, '04:00')), 'state') || '/'
          || pg_temp.lasts(9113),
  'reserved/02:00:00', 'and two hours in the night they go forward');
update public.session_rooms set retired_at = now() where id = pg_temp.u(404);
select is(pg_temp.f(pg_temp.reserve(1, 9114, 404, 'business', 18, '09:00', '10:00', 501), 'x'), 'DKO17 room_unknown',
  'a room no longer in use is reserved by nobody');

-- ── sessions and reservations ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.session(710, 502, 402, 7, '09:00', '10:00'), 'DKO15 room_reserved',
  'another practitioner gives no class in a room held for Emil');
-- asked before any class of his is in the reservation, whose own time would refuse it first
select is(pg_temp.session(717, 501, 402, 7, '08:30', '09:10'), 'DKO15 room_reserved',
  'one that starts before the reservation does not lie in it and is refused');
select is(pg_temp.session(711, 501, 402, 7, '09:15', '09:45', 15, 15), 'made',
  'Emil gives his own class in it, its first buffer starting with the reservation');
select is(pg_temp.session(712, 501, 402, 7, '10:15', '10:45', 15, 15, 302), 'made',
  'and an appointment right after, the buffers touching');
select is(pg_temp.session(713, 501, 402, 7, '11:15', '11:55', 0, 15), 'made',
  'one whose last buffer runs past the end is given, the room being free after it');
select is(public.session_room_taken(pg_temp.u(101), pg_temp.u(402), tstzrange(pg_temp.at(7, '09:00'), pg_temp.at(7, '09:10')))::text || '/'
          || public.session_room_taken(pg_temp.u(101), pg_temp.u(402), tstzrange(pg_temp.at(7, '11:00'), pg_temp.at(7, '11:10')), null, pg_temp.u(502)) || '/'
          || public.session_room_taken(pg_temp.u(101), pg_temp.u(402), tstzrange(pg_temp.at(7, '11:00'), pg_temp.at(7, '11:10')), null, pg_temp.u(501)),
  'true/true/false', 'the one answer: the room is taken for everybody, but for Emil inside his reservation');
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
          || pg_temp.f(pg_temp.reserve(2, 9051, 402, 'business', 12, '08:00', '12:00'), 'state'), 'reserved/reserved',
  'one room is blocked, the other held for Emil');
select is((select count(*) filter (where t.practitioner_id = pg_temp.u(501)) > 0 and count(*) filter (where t.practitioner_id = pg_temp.u(502)) = 0
             from public.session_free_times_core(pg_temp.u(101), pg_temp.u(302), null, (now() at time zone 'Europe/Paris')::date + 12) t), true,
  'an appointment is offered with Emil in his reservation, and not with Dalia');
update public.session_rooms set retired_at = null where id = pg_temp.u(403);

-- ── a weekly class meets a reservation ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(1, 9055, 403, 'business', 13, '17:30', '19:30', 501), 'state'), 'reserved',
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
select is(pg_temp.f(pg_temp.reserve(2, 9060, 403, 'own_work', 14, '09:00', '10:00'), 'state,pending'), 'requested:true',
  'own work in the quiet room waits for an approval');
select is(pg_temp.f(pg_temp.reserve(3, 9061, 403, 'business', 14, '09:30', '10:30'), 'by'), 'DKO17 room_taken reservation',
  'and holds the room meanwhile');
select is(pg_temp.f(pg_temp.reserve(2, 9062, 403, 'business', 14, '10:00', '11:00'), 'state'), 'reserved',
  'for the business the same room needs none');
select is((select status || ':' || action || ':' || subject_member_id || ':' || (payload ->> 'room') from public.events
            where type = 'session_room_reservation' and payload ->> 'request_id' = pg_temp.u(9060)::text),
  'pending:submitted:' || pg_temp.u(202) || ':Quiet room', 'the request waits in the validations, naming the room');
select unalike(pg_temp.run_as(1, format('select public.respond_to_event(e.id, true)::text from public.events e where e.payload ->> %L = %L',
            'request_id', pg_temp.u(9060))), 'ERR%', 'the owner accepts');
select is(pg_temp.state_of(9060), 'reserved', 'the reservation stands');
select is(pg_temp.f(pg_temp.reserve(2, 9063, 403, 'own_work', 15, '09:00', '10:00'), 'state'), 'requested', 'he asks again');
select unalike(pg_temp.run_as(1, format('select public.respond_to_event(e.id, false)::text from public.events e where e.payload ->> %L = %L',
            'request_id', pg_temp.u(9063))), 'ERR%', 'the owner refuses');
select is(pg_temp.state_of(9063) || '/' || pg_temp.f(pg_temp.reserve(3, 9064, 403, 'business', 15, '09:00', '10:00'), 'state'),
  'cancelled declined/reserved', 'refused, the room is free again and the reservation says why');
select is(pg_temp.f(pg_temp.reserve(2, 9065, 403, 'own_work', 16, '09:00', '10:00'), 'state'), 'requested', 'a third request');
select is(pg_temp.f(pg_temp.cancel(2, 9066, 9065), 'state') || '/'
          || pg_temp.asked(9065), 'cancelled/expired',
  'withdrawn by him, nobody decides on it any more');

-- ── moving ────────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.reserve(2, 9120, 402, 'business', 22, '09:00', '10:00'), 'state') || '/'
          || pg_temp.f(pg_temp.reserve(3, 9121, 402, 'business', 22, '12:00', '13:00'), 'state'), 'reserved/reserved', 'Emil and Dalia hold the room');
select is(pg_temp.f(pg_temp.move(3, 9122, 9120, 22, '10:00', '11:00'), 'x') || '/' || pg_temp.move(2, 9123, 9120, 22, '10:00', '11:00', null, 'assistant-1')
          || '/' || pg_temp.move(5, 9124, 9120, 22, '10:00', '11:00'), 'DKO17 unknown/ERR DKN01/ERR DKN01',
  'another practitioner, an assistant and a stranger move nothing of his');
select is(pg_temp.f(pg_temp.move(2, 9125, 9120, 22, '09:30', '10:30'), 'state,replayed') || ' ' || pg_temp.held(9120),
  'reserved:false Studio A 22 09:30-10:30', 'he moves it half an hour, over its own old time');
select is(pg_temp.f(pg_temp.move(2, 9125, 9120, 22, '09:30', '10:30'), 'replayed') || '/' || pg_temp.move(2, 9125, 9120, 22, '09:30', '11:00'),
  'true/ERR DKO10', 'the same request answers again; with another end it is refused');
select is(pg_temp.f(pg_temp.move(2, 9126, 9120, 22, '12:30', '13:30'), 'by,from,until') || ' ' || pg_temp.held(9120),
  'DKO17 room_taken reservation 12:00 13:00 Studio A 22 09:30-10:30', 'onto Dalia''s time it is refused and stays where it was');
select is(pg_temp.f(pg_temp.move(2, 9127, 9120, 22, '14:00', '15:00', 401), 'state') || ' ' || pg_temp.held(9120),
  'reserved Treatment room 22 14:00-15:00', 'to another room');
select is(pg_temp.f(pg_temp.reserve(3, 9128, 402, 'business', 22, '09:30', '10:30'), 'state'), 'reserved', 'and the one it left is free');
select is(pg_temp.f(pg_temp.move(2, 9129, 9120, 62, '14:00', '15:00'), 'days'), 'DKO17 too_early 60', 'the rules hold for the new time');
select is(pg_temp.f(pg_temp.reserve(2, 9130, 402, 'business', 8, '09:00', '12:00'), 'state') || '/' || pg_temp.session(731, 501, 402, 8, '10:00', '11:00'),
  'reserved/made', 'he plans a class in a reservation');
insert into public.session_bookings (workspace_id, session_id, member_id, state) values (pg_temp.u(101), pg_temp.u(731), pg_temp.u(204), 'booked');
select is(pg_temp.f(pg_temp.move(2, 9131, 9130, 8, '13:00', '15:00'), 'people') || ' ' || pg_temp.held(9130),
  'DKO17 people_booked 1 Studio A 8 09:00-12:00', 'with a person booked in it, it does not move, and says how many');
update public.session_bookings set state = 'cancelled', cancelled_at = now() where session_id = pg_temp.u(731);
select is(pg_temp.f(pg_temp.move(2, 9132, 9130, 8, '13:00', '15:00'), 'state') || '/'
          || (select state || ' ' || to_char(starts_at at time zone 'Europe/Paris', 'HH24:MI') from public.sessions where id = pg_temp.u(731)),
  'reserved/scheduled 10:00', 'without them it moves, and the class stays where it is');
select is(pg_temp.f(pg_temp.reserve(2, 9133, 403, 'own_work', 24, '09:00', '10:00'), 'state') || '/'
          || pg_temp.f(pg_temp.move(1, 9134, 9133, 24, '10:00', '11:00'), 'state'), 'requested/requested',
  'whoever manages the services moves a request without deciding it');
select is((select string_agg(status, ',' order by status) from public.events
            where payload ->> 'request_id' in (pg_temp.u(9133)::text, pg_temp.u(9134)::text)), 'expired,pending', 'and only its new time is put to the validators');
select is((select actor_member_id || '/' || subject_member_id from public.events where payload ->> 'request_id' = pg_temp.u(9134)::text),
  pg_temp.u(201) || '/' || pg_temp.u(202), 'the owner is the one who asks now, for Emil');
select is(split_part(pg_temp.answer(1, 9134, true), ' ', 2) || '/' || pg_temp.state_of(9133), 'DKN01/requested',
  'the owner, who moved it, does not accept it');
select is(split_part(pg_temp.answer(2, 9134, true), ' ', 2) || '/' || pg_temp.state_of(9133), 'DKN01/requested', 'nor does Emil, whom it is for');
select unalike(pg_temp.answer(6, 9134, true), 'ERR%', 'Ada, another validator, does');
select is(pg_temp.outcome(2, 9134) || '/' || pg_temp.outcome(3, 9134), 'confirmed/null',
  'Emil reads the decision on his reservation, whoever moved it; Dalia does not');
select is(pg_temp.state_of(9133) || '/' || pg_temp.f(pg_temp.move(2, 9135, 9133, 24, '11:00', '12:00'), 'state'), 'reserved/requested',
  'once accepted, a move by Emil asks again');
select unalike(pg_temp.answer(1, 9135, false), 'ERR%', 'which the owner decides, not having asked for it');
select is(pg_temp.outcome(2, 9135) || '/' || pg_temp.state_of(9133), 'rejected/cancelled declined', 'Emil reads that it is refused');
select is(pg_temp.f(pg_temp.reserve(1, 9140, 403, 'own_work', 23, '09:00', '10:00', 501), 'state') || '/'
          || pg_temp.asked(9140), 'reserved/none',
  'what the owner reserves for Emil needs no approval and puts none to anybody');
-- were it to wait for one, it would not be the owner's to give
update public.session_room_reservations set state = 'requested' where id = pg_temp.rid(9140);
select lives_ok(format('select public.session_room_reservation_ask(%L, %L, %L)', pg_temp.rid(9140), pg_temp.u(9141), pg_temp.u(201)),
  'a request the owner makes for Emil');
select is(split_part(pg_temp.answer(1, 9141, true), ' ', 2) || '/' || pg_temp.state_of(9140), 'DKN01/requested',
  'is not accepted by the owner, who asked');
select unalike(pg_temp.answer(6, 9141, true), 'ERR%', 'another validator accepts it');
select is(pg_temp.outcome(2, 9141) || '/' || pg_temp.state_of(9140), 'confirmed/reserved', 'and Emil reads that he has the room');

-- ── cancelling ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.cancel(3, 9070, 9001), 'x'), 'DKO17 unknown', 'another practitioner''s reservation is not hers to cancel');
select is(pg_temp.cancel(2, 9071, 9001, 'assistant-1'), 'ERR DKN01', 'an assistant cancels nothing');
select is(pg_temp.f(pg_temp.cancel(2, 9072, 9001), 'state,sessions_left,replayed'), 'cancelled:0:false', 'Emil cancels his own');
select is(pg_temp.f(pg_temp.cancel(2, 9072, 9001), 'state,replayed'), 'cancelled:true', 'the same request answers again');
select is(pg_temp.f(pg_temp.cancel(2, 9073, 9001), 'state'), 'DKO17 not_live cancelled', 'a cancelled one is not cancelled twice');
select is(pg_temp.f(pg_temp.reserve(3, 9074, 401, 'business', 5, '09:00', '12:00'), 'state'), 'reserved', 'the room is free again');
do $$ begin
  perform set_config('t.booked', pg_temp.run_as(1, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(9075), pg_temp.u(711), pg_temp.u(204))), true);
end $$;
select is(pg_temp.f(current_setting('t.booked'), 'state'), 'booked', 'Carl is booked in the class inside the reservation');
select is(pg_temp.f(pg_temp.cancel(1, 9076, 9021), 'people'), 'DKO17 people_booked 1',
  'a reservation with people booked is not cancelled, even by the owner, and says how many');
update public.session_bookings set state = 'cancelled', cancelled_at = now() where session_id = pg_temp.u(711);
select is(pg_temp.f(pg_temp.cancel(2, 9077, 9021), 'state,sessions_left'), 'cancelled:3',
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
select is(pg_temp.run_as(2, format('insert into public.session_room_reservations (workspace_id, room_id, practitioner_id, purpose, starts_at, ends_at, occupied) values (%L, %L, %L, %L, %L, %L, %L) returning id::text',
            pg_temp.u(101), pg_temp.u(401), pg_temp.u(501), 'business', pg_temp.at(20, '09:00'), pg_temp.at(20, '10:00'),
            tstzrange(pg_temp.at(20, '09:00'), pg_temp.at(20, '10:00')))), 'ERR 42501',
  'nobody writes a reservation past the command');
select is(pg_temp.run_as(4, 'select count(*)::text from public.session_room_reservations'), '0', 'nor reads the table without the services'' right');

select is((select count(*)::int from pg_proc p cross join unnest(array['anon', 'authenticated']) r
            where p.pronamespace = 'public'::regnamespace and has_function_privilege(r, p.oid, 'execute')
              and p.proname in ('session_room_taken', 'session_room_takers', 'session_room_reserve_core', 'session_room_reservation_release',
                                'session_room_reservation_of', 'mcp_op_reserve_room', 'mcp_target_reserve_room')), 0,
  'no client calls what the commands are made of');

-- ── what whoever only issues invoices reads ───────────────────────────────────────────────────────────────────────
-- day 29: 9401 to 9403 are hired (to come, owed, invoiced), 9404 is for his own work and costs nothing, 9405 is for the business,
-- 9406 is hired and still waits for an approval
do $$ begin
  perform pg_temp.reserve(1, 9401, 401, 'own_work', 29, '09:00', '10:00', 501, 'Private');
  perform pg_temp.reserve(1, 9402, 401, 'own_work', 29, '11:00', '12:00', 501, 'Private');
  perform pg_temp.reserve(1, 9403, 401, 'own_work', 29, '13:00', '14:00', 501, 'Private');
  perform pg_temp.reserve(1, 9404, 401, 'own_work', 29, '15:00', '16:00', 501, 'Private');
  perform pg_temp.reserve(1, 9405, 402, 'business', 29, '16:00', '17:00', 501, 'Private');
  perform pg_temp.reserve(2, 9406, 403, 'own_work', 29, '17:00', '18:00');
end $$;
insert into public.session_room_hires (workspace_id, reservation_id, practitioner_id, room_id, starts_at, ends_at, owner_kind, unit, mode,
                                       units, unit_price_minor, amount_minor, currency, cancel_until, late_share_percent)
select x.workspace_id, x.id, x.practitioner_id, x.room_id, x.starts_at, x.ends_at, 'session_room', 'hour', 'per_unit', 1, 2400, 2400, 'EUR', x.starts_at, 50
  from public.session_room_reservations x where x.id in (pg_temp.rid(9401), pg_temp.rid(9402), pg_temp.rid(9403), pg_temp.rid(9406));
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                             workspace_name, issuer_name, signature)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(202), pg_temp.u(201), 'R-1', 'Room hire', '[]', 2400, 'EUR', 'Emil', 'Studio Rooms', 'Owner', 'sig');
insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, service_date, description, unit, units, unit_price_minor,
                                              amount_minor, currency, invoice_id)
values (pg_temp.u(101), pg_temp.rid(9402), 'hire', public.workspace_today(pg_temp.u(101)), 'Treatment room', 'hour', 1, 2400, 2400, 'EUR', null),
       (pg_temp.u(101), pg_temp.rid(9403), 'hire', public.workspace_today(pg_temp.u(101)), 'Treatment room', 'hour', 1, 2400, 2400, 'EUR', pg_temp.u(801));
-- another business, where the stranger issues the invoices
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions)
select pg_temp.u(102), 'Studio Next Door', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), 'dev', f.flags, '{"member": ["issueInvoices"]}'
  from (select '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "services": true, "sessions": true,
                 "sessionRoomReservations": true, "sessionRoomHire": true}'::jsonb as flags) f;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(301), pg_temp.u(102), pg_temp.u(5), false, false, 'active', '2026-01-01');
update public.workspaces set role_permissions = '{"member": ["issueInvoices"]}',
       feature_flags = feature_flags || '{"invoicing": true, "standaloneInvoicing": true, "billingCustomers": true, "sessionRoomHire": true}'
 where id = pg_temp.u(101);
-- what person [p_user] reads from [p_from] to [p_to], a line each: the hour, the room, whom it is for, the note, the state of the hire
create function pg_temp.holds(p_user int, p_ws int default 101, p_from timestamptz default pg_temp.at(29, '00:00'),
                              p_to timestamptz default pg_temp.at(29, '23:59')) returns text language sql as $f$
  select pg_temp.run_as(p_user, format($q$select coalesce(string_agg(concat_ws(' ', to_char((x ->> 'held_from')::timestamptz at time zone 'Europe/Paris', 'HH24'),
      split_part(x ->> 'room', ' ', 1), x ->> 'practitioner', x ->> 'note', x ->> 'hire'), ', ' order by x ->> 'held_from'), 'nothing')
    from jsonb_array_elements(public.session_room_reservations_v1(%L, %L, %L)) x$q$, pg_temp.u(p_ws), p_from, p_to))
$f$;
select is(pg_temp.holds(4), '09 Treatment Emil to_come, 11 Treatment Emil due, 13 Treatment Emil invoiced, 15 Treatment, 16 Studio, 17 Quiet',
  'Carl, who only issues invoices, reads the hired rooms with the state of the hire; one that costs nothing, one for the business and one still waiting are taken');
select is(pg_temp.run_as(4, format($q$select string_agg(distinct (select string_agg(k, ',' order by k) from jsonb_object_keys(x) k), ' / ')
            from jsonb_array_elements(public.session_room_reservations_v1(%L, %L, %L)) x$q$, pg_temp.u(101), pg_temp.at(29, '00:00'), pg_temp.at(29, '23:59'))),
  'ends_at,held_from,held_until,hire,mine,practitioner,practitioner_id,reservation_id,room,room_id,starts_at / held_from,held_until,mine,room,room_id',
  'exactly these fields: no purpose, no note, nobody who made or moved it');
select is(pg_temp.holds(1), '09 Treatment Emil Private, 11 Treatment Emil Private, 13 Treatment Emil Private, 15 Treatment Emil Private, 16 Studio Emil Private, 17 Quiet Emil',
  'the owner reads what they read before');
select is(pg_temp.holds(2), '09 Treatment Emil Private, 11 Treatment Emil Private, 13 Treatment Emil Private, 15 Treatment Emil Private, 16 Studio Emil Private, 17 Quiet Emil',
  'and so does Emil, for whom they are');
select is(pg_temp.holds(5) || ' / ' || pg_temp.holds(5, 102), 'ERR DKN01 / nothing', 'whoever issues the invoices of another business reads nothing of this one');
update public.session_room_reservations set starts_at = now() - interval '3 hours', ends_at = now() - interval '2 hours',
       occupied = tstzrange(now() - interval '3 hours', now() - interval '2 hours', '[)') where id = pg_temp.rid(9401);
select is(split_part(pg_temp.holds(4, 101, now() - interval '3 hours', now() - interval '2 hours'), ' ', 4), 'due', 'a hire is owed once the room was used');
delete from public.session_practitioner_engagements where practitioner_id = pg_temp.u(501);
insert into public.session_practitioner_engagements (workspace_id, practitioner_id, kind, valid_from) values (pg_temp.u(101), pg_temp.u(501), 'employee', '2026-01-01');
select is(split_part(pg_temp.holds(4, 101, now() - interval '3 hours', now() - interval '2 hours'), ' ', 4), 'due', 'an employment entered later changes nothing about it');
update public.session_room_hires set employment_asked = true where reservation_id = pg_temp.rid(9401);
select is(split_part(pg_temp.holds(4, 101, now() - interval '3 hours', now() - interval '2 hours'), ' ', 3), '', 'one that was over before agreed prices stayed will not be invoiced, so the room is only taken');
update public.workspaces set role_permissions = '{"member": ["viewRoster"]}' where id = pg_temp.u(101);
select is(pg_temp.holds(4), '11 Treatment, 13 Treatment, 15 Treatment, 16 Studio, 17 Quiet', 'whoever may see the roster reads that the rooms are taken');
update public.workspaces set role_permissions = '{"member": ["issueInvoices"]}', feature_flags = feature_flags || '{"sessionRoomHire": false}' where id = pg_temp.u(101);
select is(pg_temp.holds(4), 'ERR DKN01', 'and with no room hired out, whoever issues invoices reads nothing');
update public.workspaces set role_permissions = '{"member": ["makeReservations", "reserveRooms"]}' where id = pg_temp.u(101);

-- ── which rooms are free at a time ────────────────────────────────────────────────────────────────────────────────
-- what person [p_user] is told of each room, in the order it is listed: free, waits, or the reason and who holds it
create function pg_temp.check_at(p_user int, p_purpose text, p_day int, p_from text, p_to text, p_moving int default null)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format($q$select string_agg(split_part(c ->> 'name', ' ', 1) || ' ' || case
             when (c ->> 'waits')::boolean then 'waits' when (c ->> 'free')::boolean then 'free'
             else concat_ws(' ', c #>> '{refusal,reason}', c #>> '{refusal,by}', c #>> '{refusal,from}') end, ', ' order by o)
    from jsonb_array_elements(public.session_room_reserve_check_v1(%L, %L, %L, %L, %L)) with ordinality t(c, o)$q$,
    pg_temp.u(101), p_purpose, pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    case when p_moving is null then null else pg_temp.rid(p_moving) end))
$f$;
do $$ begin
  perform pg_temp.reserve(2, 9301, 401, 'business', 28, '09:00', '12:00');
  perform pg_temp.reserve(1, 9302, 403, 'not_bookable', 28, '09:00', '10:00');
  perform pg_temp.reserve(2, 9303, 403, 'own_work', 28, '14:00', '15:00');
  perform pg_temp.session(760, 502, 402, 28, '10:00', '11:00');
end $$;
select is(pg_temp.check_at(2, 'business', 28, '09:30', '10:30'),
  'Quiet room_taken reservation 09:00, Studio room_taken class 10:00, Treatment room_taken reservation 09:00',
  'each room says what holds it then, and from when; a room not in use is not listed');
select is(pg_temp.check_at(2, 'own_work', 28, '12:00', '13:00'), 'Quiet waits, Studio own_work_closed, Treatment free',
  'for his own work Emil reads a free room, one that waits for an approval, and one not open to it');
select is(pg_temp.check_at(1, 'own_work', 28, '12:00', '13:00'), 'Quiet free, Studio free, Treatment free',
  'whoever manages the services is not bound by the rules');
select is(pg_temp.check_at(2, 'own_work', 28, '06:00', '07:00'), 'Quiet hours 08:00, Studio own_work_closed, Treatment hours 08:00',
  'a time outside the hours names them');
select is(pg_temp.check_at(2, null, 28, '10:00', '11:30', 9301), 'Quiet free, Studio room_taken class 10:00, Treatment free',
  'a reservation that moves does not stand in its own way');
select is(pg_temp.check_at(1, null, 28, '14:30', '15:30', 9303), 'Quiet waits, Studio waits, Treatment waits',
  'a request a manager moves still waits for somebody else');
select is(pg_temp.check_at(3, null, 28, '10:00', '11:30', 9301), 'ERR DKO17 {"reason": "unknown"}', 'nobody asks about another''s reservation');
select is(pg_temp.check_at(2, 'not_bookable', 28, '12:00', '13:00') || '/' || pg_temp.check_at(4, 'business', 28, '12:00', '13:00'),
  'ERR DKO17 {"reason": "purpose"}/ERR DKO17 {"reason": "not_own"}',
  'a block is asked for by whoever manages the services, and a reservation by a practitioner');
select is(pg_temp.check_at(2, 'business', 28, '13:00', '12:00'), 'ERR DKO17 {"reason": "times"}', 'a time that ends before it starts is refused');
select is(pg_temp.check_at(5, 'business', 28, '12:00', '13:00'), 'ERR DKN01', 'a stranger is told nothing');

-- ── the assistant ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Emil and Carl each connected an assistant that may reserve a room
insert into auth.identities (id, provider_id, user_id, identity_data, provider, created_at, updated_at)
select gen_random_uuid(), 'google-9511-' || n, pg_temp.u(n), jsonb_build_object('sub', 'google-9511-' || n), 'google', now(), now()
  from unnest(array[2, 4]) n;
delete from public.identity_authority;
insert into public.identity_authority (kind, issuer) values ('native', 'https://auth.deskilo.test/auth/v1');
insert into public.mcp_clients (client_id, name) values ('claude-test', 'Test assistant') on conflict do nothing;
update public.mcp_runtime set enabled = true;
update public.mcp_limits set calls_per_minute = 1000, mutations_per_minute = 100;
do $$
declare n int;
begin
  foreach n in array array[2, 4] loop
    perform pg_temp.act_as(n);
    perform public.finalize_identity_binding();
  end loop;
  perform set_config('request.jwt.claims', '', true);
end $$;
insert into public.mcp_eligibility_grants (installation_id, binding_id, local_user_id, decision_id, decision, status, decided_by, expires_at)
select public.installation_id(), id, local_user_id, gen_random_uuid(), 'approved', 'active', local_user_id, now() + make_interval(days => 30)
  from public.identity_bindings where local_user_id in (pg_temp.u(2), pg_temp.u(4)) and status = 'active';
insert into public.workspace_mcp_policies (workspace_id, installation_id, revision, enabled, operations, target_ceiling)
values (pg_temp.u(101), public.installation_id(), 1, true, array['reserve_room'], 'workspace');
insert into public.mcp_connections (installation_id, local_user_id, binding_id, client_id)
select public.installation_id(), local_user_id, id, 'claude-test' from public.identity_bindings
 where local_user_id in (pg_temp.u(2), pg_temp.u(4)) and status = 'active';
insert into public.mcp_connection_scopes (connection_id, workspace_id, operations, target_ceiling)
select id, pg_temp.u(101), array['reserve_room'], 'workspace' from public.mcp_connections where local_user_id in (pg_temp.u(2), pg_temp.u(4));

select is(pg_temp.ask(2, 9200, ' treatment ROOM', 'own_work', 25, '10:00', '11:00'), 'requires_confirmation:',
  'Emil''s assistant asks for a room, and he is to confirm it in the app');
select is((select count(*)::int from public.session_room_reservations where starts_at = pg_temp.at(25, '10:00')), 0, 'nothing is reserved before it');
select is((select format('%s %s %s', c.preview #>> '{target,room}', c.preview #>> '{target,purpose}', right(c.preview #>> '{target,starts_local}', 5))
             from public.mcp_action_confirmations c where c.request_id = pg_temp.u(9200)), 'Treatment room own_work 10:00',
  'he is shown the room, the purpose and the time by the business''s clock');
select is(pg_temp.ask(2, 9201, 'Treatment room', 'cleaning', 25, '10:00', '11:00') || '/' || pg_temp.ask(2, 9202, 'Treatment room', 'not_bookable', 25, '10:00', '11:00')
          || '/' || pg_temp.ask(2, 9203, 'Ballroom', 'own_work', 25, '10:00', '11:00'),
  'validation_error:invalid_arguments/validation_error:invalid_arguments/not_found:not_found',
  'another purpose, a blocked room and a room of no such name are put to nobody');
select is(pg_temp.confirm(2, 9200) || ' ' || pg_temp.ask(2, 9200, ' treatment ROOM', 'own_work', 25, '10:00', '11:00', 'state,room,pending'),
  'acknowledged completed: reserved:Treatment room:false', 'confirmed, the same request reserves it');
select is(pg_temp.ask(2, 9200, ' treatment ROOM', 'own_work', 25, '10:00', '11:00', 'state') || ' '
          || (select count(*) || ' ' || bool_and(practitioner_id = pg_temp.u(501) and reserved_by = pg_temp.u(202)) from public.session_room_reservations
               where starts_at = pg_temp.at(25, '10:00')), 'completed: reserved 1 true', 'sent again it reserves nothing more: one, held for Emil');
select is(pg_temp.ask(2, 9204, 'Treatment room', 'business', 25, '10:30', '11:30') || ' ' || pg_temp.confirm(2, 9204) || ' '
          || pg_temp.ask(2, 9204, 'Treatment room', 'business', 25, '10:30', '11:30', 'by,from,until'),
  'requires_confirmation: acknowledged conflict:room_taken reservation:10:00:11:00', 'a room taken is refused with what holds it and when');
select is(pg_temp.ask(2, 9205, 'Quiet room', 'own_work', 25, '10:00', '11:00') || ' ' || pg_temp.confirm(2, 9205) || ' '
          || pg_temp.ask(2, 9205, 'Quiet room', 'own_work', 25, '10:00', '11:00', 'state'),
  'requires_confirmation: acknowledged pending_validation: requested', 'where the business approves it, it is said to wait');
select is(pg_temp.ask(4, 9206, 'Treatment room', 'own_work', 26, '10:00', '11:00') || ' ' || pg_temp.confirm(4, 9206) || ' '
          || pg_temp.ask(4, 9206, 'Treatment room', 'own_work', 26, '10:00', '11:00'),
  'requires_confirmation: acknowledged conflict:not_own', 'for Carl, who practises nothing, it reserves nothing');

-- ── the feature and the right taken away ──────────────────────────────────────────────────────────────────────────
update public.workspaces set feature_flags = feature_flags || '{"sessionRoomReservations": false}' where id = pg_temp.u(101);
select is(pg_temp.reserve(2, 9080, 401, 'business', 21, '09:00', '10:00'), 'ERR DKN01', 'with the feature off nobody reserves');
select is(pg_temp.check_at(1, 'business', 28, '12:00', '13:00'), 'ERR DKN01', 'nor asks which rooms are free');
select is(pg_temp.session(720, 502, 402, 11, '13:00', '14:00'), 'DKO15 room_reserved', 'what is reserved still holds its room');
select is(pg_temp.f(pg_temp.cancel(1, 9081, 9047), 'state'), 'cancelled', 'and can still be cancelled');
update public.workspaces set feature_flags = feature_flags || '{"sessionRoomReservations": true}',
       role_permissions = '{"member": ["makeReservations"]}' where id = pg_temp.u(101);
select is(pg_temp.reserve(2, 9082, 401, 'business', 21, '09:00', '10:00'), 'ERR DKN01', 'without the right a practitioner reserves nothing');

select is(pg_temp.move(2, 9083, 9130, 8, '15:00', '16:00') || '/' || pg_temp.f(pg_temp.cancel(2, 9084, 9062), 'state'), 'ERR DKN01/cancelled',
  'nor moves one, but gives his own up');
select is(pg_temp.ask(2, 9207, 'Treatment room', 'own_work', 27, '10:00', '11:00'), 'denied:not_exposed', 'and his assistant puts nothing to him');

-- ── a room given its place while it is reserved ───────────────────────────────────────────────────────────────────
insert into public.reservations (workspace_id, member_id, office_id, starts_at, ends_at)
values (pg_temp.u(101), pg_temp.u(204), pg_temp.u(602), pg_temp.at(28, '14:30'), pg_temp.at(28, '16:00'));
update public.session_rooms set place_kind = 'level', place_id = pg_temp.u(601) where id = pg_temp.u(403);
select is(pg_temp.run_as(1, format('select string_agg(concat_ws(%L, c ->> %L, c ->> %L, coalesce(c ->> %L, %L), to_char((c ->> %L)::timestamptz at time zone %L, %L)), %L) from jsonb_array_elements(public.session_room_place_clashes_v1(%L, %L)) c',
            '|', 'place', 'class', 'session_id', 'none', 'class_starts_at', 'Europe/Paris', 'HH24:MI', ',', pg_temp.u(101), pg_temp.u(403))),
  'Studio A||none|14:00', 'the booking that meets a reservation of the room is listed, with no class to name');

select * from finish();
rollback;
