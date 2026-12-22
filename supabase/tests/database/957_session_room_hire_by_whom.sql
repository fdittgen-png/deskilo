-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who made and who moved a hired room decides what giving it up costs its practitioner (session_room_hire_terms_for). The
-- late share is owed only by a practitioner who made or last moved the reservation themselves and cancels it themselves; what
-- the business reserves or moves for them they cancel for nothing until it starts, and its own cancellation costs nobody
-- anything. A move by the business to a time no longer than before costs the lower of the two amounts, a longer one is quoted
-- anew. A move by the practitioner is quoted anew and keeps a deadline already missed, over any number of moves; only a move
-- by the business clears it. Whoever manages the services and is the practitioner acts as the practitioner. The quote names
-- the terms that are then frozen, and the list says who made and who moved a reservation. Rolled back.
begin;
select plan(38);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009571' || lpad(n::text, 4, '0'))::uuid;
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
create function pg_temp.move(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text, p_room int default null,
                             p_client text default null) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), pg_temp.rid(p_of), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to),
    pg_temp.u(p_room)), p_client)
$f$;
-- person [p_user] prices room [p_room] by the hour, for everyone or for one practitioner; null takes the price away
create function pg_temp.rate(p_user int, p_room int, p_minor int, p_practitioner int default null, p_ws int default 101)
returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_price_rule_lines_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(p_ws),
    'session_room', pg_temp.u(p_room),
    case when p_minor is null then '[]' else format('[{"unit": "hour", "price_minor": %s}]', p_minor) end, pg_temp.u(p_practitioner)))
$f$;
-- the prices kept for the reservation of request [p_req], the one in force first
create function pg_temp.prices(p_req int) returns text language sql as $f$
  select coalesce(string_agg(concat_ws(' ', units, unit, unit_price_minor, amount_minor, currency), ', '
                             order by superseded_at desc nulls first), 'none')
    from public.session_room_hires where reservation_id = pg_temp.rid(p_req)
$f$;
-- moves the reservation of [p_req] and its price to start at [p_at], as if it had been made for then
create function pg_temp.shift(p_req int, p_at timestamptz) returns void language plpgsql as $f$
begin
  update public.session_room_hires set cancel_until = cancel_until + (p_at - starts_at), starts_at = p_at, ends_at = ends_at + (p_at - starts_at)
   where reservation_id = pg_temp.rid(p_req) and superseded_at is null;
  update public.session_room_reservations set starts_at = p_at, ends_at = ends_at + (p_at - starts_at),
         occupied = tstzrange(p_at - make_interval(mins => buffer_before_minutes),
                              ends_at + (p_at - starts_at) + make_interval(mins => buffer_after_minutes), '[)') where id = pg_temp.rid(p_req);
end $f$;
create function pg_temp.link(p_user int, p_practitioner int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.session_practitioner_billing_customer_set_v1(%L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_practitioner), pg_temp.u(p_member)))
$f$;
create function pg_temp.setting(p_key text, p_value jsonb) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(1, format('select public.set_setting(%L, %L, %L, %L)::text', pg_temp.u(101), 'sessions.room_hire_' || p_key, p_value, '')), 'status')
$f$;
create function pg_temp.switch(p_feature text, p_on boolean) returns void language sql as $f$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_feature, p_on) where id = pg_temp.u(101)
$f$;
grant execute on all functions in schema pg_temp to authenticated;
-- the price in force for [p_req], and whether cancelling is free until the start, until a deadline, or no longer
create function pg_temp.terms(p_req int) returns text language sql as $f$
  select coalesce((select h.amount_minor || ' ' || case when h.cancel_until = h.starts_at then 'free' when h.cancel_until < now() then 'missed' else 'deadline' end
    from public.session_room_hires h where h.reservation_id = pg_temp.rid(p_req) and h.superseded_at is null), 'none')
$f$;
-- person [p_user] asks what moving [p_of] costs, moves it, and what was then frozen: the same, or both
create function pg_temp.moves(p_user int, p_req int, p_of int, p_day int, p_from text, p_to text, p_room int default 401)
returns text language plpgsql as $f$
declare v jsonb; v_told text; v_state text;
begin
  v := pg_temp.run_as(p_user, format('select public.session_room_hire_quote_v1(%L, %L, %L, %L, null, %L)::text', pg_temp.u(101),
    pg_temp.u(p_room), pg_temp.at(p_day, p_from), pg_temp.at(p_day, p_to), pg_temp.rid(p_of)))::jsonb;
  v_told := case when (v ->> 'hidden')::boolean then 'hidden' when (v ->> 'charged')::boolean then (v ->> 'amount_minor') || ' ' || case
    when (v ->> 'cancel_until')::timestamptz = pg_temp.at(p_day, p_from) then 'free' when (v ->> 'cancel_until')::timestamptz < now() then 'missed' else 'deadline' end else 'none' end;
  v_state := pg_temp.f(pg_temp.move(p_user, p_req, p_of, p_day, p_from, p_to, p_room), 'state');
  return case when v_state is distinct from 'reserved' then v_state when v_told = pg_temp.terms(p_of) then v_told
              else 'told ' || v_told || ', frozen ' || pg_temp.terms(p_of) end;
end $f$;
-- what is owed for the reservation of [p_req]; a function, so that it sees what the same statement has just written
create function pg_temp.owes(p_req int) returns text language sql as $f$
  select coalesce((select c.kind || ' ' || c.amount_minor from public.session_room_hire_charges c where c.reservation_id = pg_temp.rid(p_req)), 'none')
$f$;
-- [p_of] is [p_away] from its start; person [p_user] cancels it: whether something is owed, and what
create function pg_temp.gives_up(p_user int, p_req int, p_of int, p_away interval) returns text language plpgsql as $f$
declare v text;
begin
  perform pg_temp.shift(p_of, now() + p_away);
  v := pg_temp.f(pg_temp.cancel(p_user, p_req, p_of), 'late_charge');
  return v || ' ' || pg_temp.owes(p_of);
end $f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'hire9571-' || n || '@example.test',
       '', now(), now(), now() from unnest(array[1, 2, 4]) n;
update public.profiles set display_name = case id when pg_temp.u(1) then 'Olga Boss' when pg_temp.u(2) then 'Emil Petit' else 'Mia Roy' end
 where id in (pg_temp.u(1), pg_temp.u(2), pg_temp.u(4));
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags, role_permissions)
values (pg_temp.u(101), 'Studio By Whom', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'dev',
  '{"configurableSettings": true, "invoicing": true, "standaloneInvoicing": true, "services": true, "billingCustomers": true,
    "sessions": true, "sessionRoomReservations": true, "sessionRoomHire": true}',
  '{"member": ["makeReservations", "reserveRooms"], "admin": ["manageServices", "reserveRooms"]}');
-- 201 Olga, the business; 202 Emil practises; 204 Mia practises too, and manages the services
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n in (1, 4), 'active', '2026-01-01' from unnest(array[1, 2, 4]) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, supply_class)
values (pg_temp.u(301), pg_temp.u(101), 'Room hire', 0, 60, 'class', 1, 'on_site', 'general');
insert into public.session_rooms (id, workspace_id, name, kind, capacity, reserve_own_work) values
  (pg_temp.u(401), pg_temp.u(101), 'Treatment room', 'treatment', 6, true);
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(502), pg_temp.u(101), 'Emil', pg_temp.u(202)), (pg_temp.u(504), pg_temp.u(101), 'Mia', pg_temp.u(204));
select is(pg_temp.link(1, 502, 202) || pg_temp.link(1, 504, 204) || pg_temp.setting('service', to_jsonb(pg_temp.u(301))) || ' ' || pg_temp.setting('late_share', '50')
  || pg_temp.rate(1, 401, 2400), 'saved saved', 'rooms are hired at 24.00 an hour, half of it after the deadline');

-- ── made by the practitioner, or by the business ──────────────────────────────────────────────────────────────────
select is((select string_agg(pg_temp.f(pg_temp.reserve(2, 9000 + n, 401, 'own_work', 5 + n, '09:00', '12:00'), 'state') || ' ' || pg_temp.terms(9000 + n), ', ' order by n) from generate_series(0, 2) n),
  'reserved 7200 deadline, reserved 7200 deadline, reserved 7200 deadline', 'Emil reserves for himself: he has a deadline');
select is(pg_temp.gives_up(2, 9100, 9000, interval '24 hours 1 minute'), 'false none', 'he cancels a minute before it: nothing');
select is(pg_temp.gives_up(2, 9101, 9001, interval '23 hours 59 minutes'), 'true late_cancellation 3600', 'a minute after it: half');
select is(pg_temp.gives_up(1, 9102, 9002, interval '23 hours 59 minutes'), 'false none', 'the business cancels after it: nothing');
select is((select string_agg(pg_temp.f(pg_temp.reserve(1, 9010 + n, 401, 'own_work', 5 + n, '09:00', '12:00', 502), 'state') || ' ' || pg_temp.terms(9010 + n), ', ' order by n) from generate_series(0, 3) n),
  'reserved 7200 free, reserved 7200 free, reserved 7200 free, reserved 7200 free', 'the business reserves for him: the price is frozen, and he may cancel until the start');
select is(pg_temp.gives_up(2, 9110, 9010, interval '24 hours 1 minute') || ', ' || pg_temp.gives_up(2, 9111, 9011, interval '23 hours 59 minutes') || ', '
  || pg_temp.gives_up(2, 9112, 9012, interval '1 minute') || ', ' || pg_temp.gives_up(1, 9113, 9013, interval '23 hours 59 minutes'), 'false none, false none, false none, false none',
  'nobody owes anything for it, before the usual deadline, after it or a minute before the start');
select is(pg_temp.f(pg_temp.reserve(4, 9020, 401, 'own_work', 5, '09:00', '12:00', 504), 'state') || ' ' || pg_temp.terms(9020), 'reserved 7200 deadline', 'Mia manages the services, and for her own room she is the practitioner');
select is(pg_temp.gives_up(4, 9120, 9020, interval '23 hours 59 minutes'), 'true late_cancellation 3600', 'she owes the half like anyone');
select is(pg_temp.f(pg_temp.reserve(4, 9021, 401, 'own_work', 5, '09:00', '12:00', 502), 'state') || ' ' || pg_temp.terms(9021) || ', ' || pg_temp.gives_up(2, 9121, 9021, interval '23 hours 59 minutes'),
  'reserved 7200 free, false none', 'for Emil she is the business');
select is(pg_temp.run_as(1, format('select public.session_room_hire_quote_v1(%L, %L, %L, %L, %L)::jsonb ->> %L', pg_temp.u(101), pg_temp.u(401), pg_temp.at(5, '09:00'), pg_temp.at(5, '12:00'), pg_temp.u(502), 'cancel_until'))::timestamptz,
  pg_temp.at(5, '09:00'), 'asked before reserving for him, the price says that he may cancel until the start');
select is(pg_temp.run_as(2, format('select public.session_room_hire_quote_v1(%L, %L, %L, %L)::jsonb ->> %L', pg_temp.u(101), pg_temp.u(401), pg_temp.at(5, '09:00'), pg_temp.at(5, '12:00'), 'cancel_until'))::timestamptz,
  pg_temp.at(5, '09:00') - interval '24 hours', 'asked by himself, it says his deadline');

-- ── moved by the business ─────────────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(pg_temp.f(pg_temp.reserve(2, 9030 + n, 401, 'own_work', 5 + n, '09:00', '12:00'), 'state'), ' ') from generate_series(0, 6) n),
  'reserved reserved reserved reserved reserved reserved reserved', 'Emil reserves seven times three hours at 24.00');
select is(pg_temp.rate(1, 401, 3000) || pg_temp.moves(1, 9200, 9030, 5, '13:00', '16:00') || ' ' || pg_temp.prices(9030), '7200 free 3 hour 2400 7200 EUR, 3 hour 2400 7200 EUR', 'as long as before and dearer now: the old amount');
select is(pg_temp.rate(1, 401, 5000) || pg_temp.moves(1, 9201, 9031, 6, '13:00', '15:00') || ' ' || pg_temp.prices(9031), '7200 free 3 hour 7200 7200 EUR, 3 hour 2400 7200 EUR', 'shorter and still dearer: the old amount, as one sum');
select is(pg_temp.rate(1, 401, 2000) || pg_temp.moves(1, 9202, 9032, 7, '13:00', '16:00') || ', ' || pg_temp.moves(1, 9203, 9033, 8, '13:00', '15:00'), '6000 free, 4000 free', 'as long or shorter and cheaper now: the new amount');
select is(pg_temp.rate(1, 401, 3000) || pg_temp.moves(1, 9204, 9034, 9, '13:00', '17:00'), '12000 free', 'longer: quoted anew, and he may cancel it for nothing');
select is(pg_temp.rate(1, 401, 2400) || pg_temp.gives_up(2, 9210, 9030, interval '23 hours 59 minutes') || ', ' || pg_temp.gives_up(2, 9211, 9034, interval '23 hours 59 minutes') || ', '
  || pg_temp.gives_up(2, 9212, 9031, interval '1 minute') || ', ' || pg_temp.gives_up(1, 9213, 9032, interval '23 hours 59 minutes'), 'false none, false none, false none, false none',
  'whatever the length, nothing is owed for giving up what the business moved');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, null, 0, 15)::text', pg_temp.u(101), pg_temp.u(9205), pg_temp.rid(9035),
  pg_temp.at(10, '09:00'), pg_temp.at(10, '12:00'))), 'state') || ' ' || pg_temp.terms(9035) || ' ' || pg_temp.gives_up(2, 9214, 9035, interval '23 hours 59 minutes'), 'reserved 7200 deadline true late_cancellation 3600',
  'time to clear the room, added by the business, is not a move: his deadline stands');

-- ── moved by the practitioner ─────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.moves(2, 9220, 9033, 8, '09:00', '12:00'), '7200 deadline', 'what the business moved and he moves on is his again, with a deadline of its own');
select is(pg_temp.gives_up(2, 9221, 9033, interval '23 hours 59 minutes'), 'true late_cancellation 3600', 'a minute after it he owes the half');
select is(pg_temp.f(pg_temp.reserve(1, 9040, 401, 'own_work', 5, '09:00', '12:00', 502), 'state') || ' ' || pg_temp.moves(2, 9222, 9040, 6, '09:00', '11:00') || ' ' || pg_temp.gives_up(2, 9223, 9040, interval '24 hours 1 minute'),
  'reserved 4800 deadline false none', 'so is what the business made for him; a minute before the deadline it is free');
select pg_temp.shift(9036, now() + interval '23 hours 59 minutes');
select is(pg_temp.f(pg_temp.move(2, 9224, 9036, 20, '09:00', '12:00'), 'x') || ' ' || pg_temp.gives_up(2, 9225, 9036, interval '23 hours 59 minutes'), 'DKO17 cancel_closed true late_cancellation 3600',
  'after the deadline he moves nothing any more, and cancelling costs the half');

-- ── a deadline missed stays missed ────────────────────────────────────────────────────────────────────────────────
select is((select string_agg(pg_temp.f(pg_temp.reserve(4, 9050 + n, 401, 'own_work', 5 + n, '09:00', '12:00'), 'state'), ' ') from generate_series(0, 4) n), 'reserved reserved reserved reserved reserved', 'Mia, who may still move after the deadline, reserves five times');
select pg_temp.shift(9050, now() + interval '24 hours 1 minute');
select is(pg_temp.moves(4, 9300, 9050, 20, '09:00', '12:00') || ' ' || pg_temp.gives_up(4, 9301, 9050, interval '30 hours'), '7200 deadline false none', 'moved a minute before the deadline she has a new one');
select pg_temp.shift(9051, now() + interval '23 hours 59 minutes');
select is(pg_temp.moves(4, 9302, 9051, 20, '09:00', '12:00'), '7200 missed', 'moved a minute after it, to a day weeks away, it stays missed');
select is(pg_temp.moves(4, 9303, 9051, 21, '09:00', '11:00') || ', ' || pg_temp.moves(4, 9304, 9051, 22, '09:00', '13:00'), '4800 missed, 9600 missed', 'and after two moves more');
select is(pg_temp.f(pg_temp.cancel(4, 9305, 9051), 'late_charge') || ' ' || pg_temp.owes(9051), 'true late_cancellation 4800', 'cancelling it then still costs the half');
select pg_temp.shift(9052, now() + interval '23 hours 59 minutes');
select is(pg_temp.moves(4, 9306, 9052, 20, '09:00', '12:00') || ', ' || pg_temp.moves(1, 9307, 9052, 21, '09:00', '12:00'), '7200 missed, 7200 free', 'the business that moves it after her frees her');
select is(pg_temp.moves(4, 9308, 9052, 22, '09:00', '12:00') || ' ' || pg_temp.f(pg_temp.cancel(4, 9309, 9052), 'late_charge'), '7200 deadline false', 'and a move of hers after that has a new deadline');
select pg_temp.shift(9053, now() + interval '23 hours 59 minutes');
select is(pg_temp.moves(4, 9310, 9053, 20, '09:00', '12:00') || ', ' || pg_temp.f(pg_temp.run_as(4, format('select public.move_session_room_reservation_v1(%L, %L, %L, %L, %L, null, 0, 15)::text', pg_temp.u(101), pg_temp.u(9311), pg_temp.rid(9053),
  pg_temp.at(20, '09:00'), pg_temp.at(20, '12:00'))), 'state') || ' ' || pg_temp.terms(9053), '7200 missed, reserved 7200 missed', 'she cannot free herself by changing the time to clear the room');
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until) values
  (pg_temp.u(521), pg_temp.u(101), pg_temp.u(504), 'employee', (now() at time zone 'Europe/Paris')::date + 24, (now() at time zone 'Europe/Paris')::date + 25);
select is(pg_temp.moves(4, 9312, 9053, 24, '09:00', '12:00') || ', ' || pg_temp.moves(4, 9313, 9053, 26, '09:00', '12:00'), 'none, 7200 missed', 'nor by way of a day on which she is an employee');
update public.session_room_reservations set state = 'requested' where id = pg_temp.rid(9053);
select is(pg_temp.f(pg_temp.cancel(4, 9314, 9053), 'late_charge') || ' ' || pg_temp.owes(9053), 'true late_cancellation 3600', 'nor by a move that waits for an approval');

-- ── one that cost nothing ─────────────────────────────────────────────────────────────────────────────────────────
select pg_temp.switch('sessionRoomHire', false);
select is(pg_temp.f(pg_temp.reserve(2, 9060, 401, 'own_work', 12, '09:00', '12:00'), 'state') || ' ' || pg_temp.terms(9060), 'reserved none', 'reserved while rooms cost nothing');
select pg_temp.switch('sessionRoomHire', true);
select is(pg_temp.moves(1, 9320, 9060, 13, '09:00', '12:00') || ', ' || pg_temp.moves(1, 9321, 9060, 13, '09:00', '13:00') || ', ' || pg_temp.moves(2, 9322, 9060, 14, '09:00', '12:00'), 'none, 9600 free, 7200 deadline',
  'moved by the business it still costs nothing, unless it gets longer; moved by Emil it is priced');

-- ── who made it, who moved it ─────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.by_whom(p_user int, p_req int) returns text language sql as $f$
  select string_agg(concat_ws(' ', x #>> '{made_by,name}', x #>> '{made_by,business}') || ', ' || coalesce(concat_ws(' ', x #>> '{moved_by,name}', x #>> '{moved_by,business}'), ''), '')
    from jsonb_array_elements(pg_temp.run_as(p_user, format('select public.session_room_reservations_v1(%L, %L, %L)::text', pg_temp.u(101), now(), now() + interval '40 days'))::jsonb) x
   where x ->> 'reservation_id' = pg_temp.rid(p_req)::text
$f$;
select is(pg_temp.by_whom(2, 9060), 'Emil Petit false, Emil Petit false', 'Emil reads that he made it and moved it last');
select is(pg_temp.f(pg_temp.reserve(1, 9061, 401, 'own_work', 15, '09:00', '12:00', 502), 'state') || ' ' || pg_temp.by_whom(2, 9061), 'reserved Olga Boss true, ', 'and that the business made another, which nobody moved');
select is(pg_temp.moves(4, 9323, 9061, 16, '09:00', '12:00') || ' ' || pg_temp.by_whom(1, 9061), 'told hidden, frozen 7200 free Olga Boss true, Mia Roy true', 'who manages the services without the finances moves it without reading the price');

select * from finish();
rollback;
