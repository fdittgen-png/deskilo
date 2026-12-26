-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A class of the timetable costs what its service costs (1296): the price it is made with, what a pass, a membership and
-- a trial pay for it, a new price that reaches only what nobody booked, what stays without a price, and one count of the
-- places for every reader. Rolled back.
begin;
select plan(53);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009581' || lpad(n::text, 4, '0'))::uuid;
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
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
-- the field [k] of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb ->> k
              when p like 'ERR % {%' then split_part(p, ' ', 2) || ' ' || (substr(p, position('{' in p))::jsonb ->> 'reason')
              else p end
$f$;
-- wall time [p_time] of the business, [p_day] days from today
create function pg_temp.at(p_day int, p_time text) returns timestamptz language sql stable as $f$
  select ((now() at time zone 'Europe/Paris')::date + p_day + p_time::time) at time zone 'Europe/Paris'
$f$;
-- the session the entry [p_entry] makes [p_week] weeks after its first one, in three days
create function pg_temp.s(p_entry int, p_week int) returns uuid language sql stable as $f$
  select id from public.sessions where entry_id = pg_temp.u(p_entry)
     and recurrence_date = (now() at time zone 'Europe/Paris')::date + 3 + 7 * p_week
$f$;
create function pg_temp.price(p_session uuid) returns text language sql stable as $f$
  select coalesce(offered_price_minor::text, 'no price') || ' ' || coalesce(currency, '-') from public.sessions where id = p_session
$f$;
create function pg_temp.book(n int, p_req int, p_session uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.book_session_once(%L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(p_req), p_session, pg_temp.u(200 + n)))
$f$;
create function pg_temp.cancel(n int, p_req int, p_session uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    (select id from public.session_bookings where session_id = p_session and member_id = pg_temp.u(200 + n) and state <> 'cancelled')))
$f$;
-- the classes left on what person [n] holds (a member also holds their share of the places, counted in half-days)
create function pg_temp.left_on(n int) returns int language sql stable as $f$
  select sessions_left from public.session_entitlements where member_id = pg_temp.u(200 + n) and unit = 'session'
$f$;
-- a service's price as its owner writes it
create function pg_temp.reprice(p_service int, p_cents int) returns text language sql as $f$
  select pg_temp.run_as(1, format('update public.services set price_cents = %s where id = %L returning price_cents::text',
    p_cents, pg_temp.u(p_service)))
$f$;
create function pg_temp.generate(p_entry int) returns jsonb language sql as $f$
  select public.session_generate(pg_temp.u(p_entry), (now() at time zone 'Europe/Paris')::date + 30)
$f$;
-- where every session of the business lies in its table, and what it holds: the same text means that nothing was written
create function pg_temp.written() returns text language sql stable as $f$
  select md5(string_agg(s.ctid::text || to_jsonb(s)::text, '|' order by s.id)) from public.sessions s
   where s.workspace_id = pg_temp.u(101)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'classprice9581-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 10) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Class Price', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
-- 201 the owner; 202 Camille with a pass of ten; 203 Lena with a membership; 204 Theo with a trial; 205 Nora with nothing
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 10) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Vinyasa', 1800, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Yin yoga', 2000, 60, 'class', 12, 'on_site'),
  (pg_temp.u(303), pg_temp.u(101), 'Beginners'' course', 9000, 60, 'course', 12, 'on_site'),
  (pg_temp.u(304), pg_temp.u(101), 'Open practice', 0, 60, 'class', 12, 'on_site'),
  (pg_temp.u(305), pg_temp.u(101), 'Massage', 6000, 60, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, generate_series(301, 305) s;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(303), 'Beginners'' course', 2),
  (pg_temp.u(602), pg_temp.u(101), pg_temp.u(301), 'Vinyasa as a course', 2);
-- every entry starts in three days and is given weekly, all by Ana in Studio 1
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
  starts_local, duration_minutes, capacity, valid_from)
select pg_temp.u(e), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401), pg_temp.u(series),
       extract(isodow from d.day)::int, t::time, 60, 12, d.day
  from (values (701, 301, null, '08:00'), (702, 302, null, '10:00'), (703, 303, 601, '16:00'), (704, 304, null, '14:00'),
               (705, 301, 602, '18:00')) v(e, svc, series, t),
       (select (now() at time zone 'Europe/Paris')::date + 3 as day) d;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 16000, 'EUR'),
  (pg_temp.u(902), pg_temp.u(101), 'membership', 'Two classes a week', null, 'week', 2, null, '{}', 7900, 'EUR'),
  (pg_temp.u(903), pg_temp.u(101), 'trial', 'First class', 1, null, null, 30, '{}', 0, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(950 + n), pg_temp.u(101), pg_temp.u(200 + n), p.id,
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'quota_period', p.quota_period, 'quota', p.quota,
                          'validity_days', p.validity_days, 'category_ids', to_jsonb(p.category_ids)),
       p.sessions, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant',
       pg_temp.u(201), 'welcome'
  from (values (2, 901), (3, 902), (4, 903)) v(n, product)
  join public.session_entitlement_products p on p.id = pg_temp.u(v.product);
do $$ begin perform pg_temp.generate(e) from generate_series(701, 705) e; end $$;

-- ── the price a session is made with ──
select is(pg_temp.price(pg_temp.s(701, 0)), '1800 EUR', 'a class made by the timetable carries its service''s price');
select is(pg_temp.price(pg_temp.s(702, 0)), '2000 EUR', 'and another class the price of its own service');
select is((select count(*) filter (where pg_temp.price(id) = '2000 EUR') || ' of ' || count(*) from public.sessions
            where entry_id = pg_temp.u(702)), '4 of 4', 'every session of the entry, as far as the timetable is made');
select is(pg_temp.price(pg_temp.s(703, 0)), 'no price -', 'a course session has no price: the course is booked whole');
select is(pg_temp.price(pg_temp.s(705, 0)), 'no price -', 'nor has a class given as a course');
select is(pg_temp.price(pg_temp.s(704, 0)), 'no price -', 'a class at 0 stays free');
do $$ begin
  perform set_config('t.written', pg_temp.written(), true);
  perform pg_temp.generate(e) from generate_series(701, 705) e;
end $$;
select is(pg_temp.written(), current_setting('t.written'), 'the timetable made again writes no session');

-- ── what pays for it ──
select is(pg_temp.f(pg_temp.book(2, 1001, pg_temp.s(702, 0)), 'state'), 'booked', 'Camille books the Yin class');
select is(pg_temp.left_on(2), 9, 'her pass goes from 10 to 9');
select is(pg_temp.f(pg_temp.book(3, 1002, pg_temp.s(702, 0)), 'state'), 'booked', 'Lena books it');
select is((select b.paid_kind || ' ' || (e.sessions_left is null) from public.session_bookings b
             join public.session_entitlement_uses u on u.id = b.paid_ref join public.session_entitlements e on e.id = u.entitlement_id
            where b.session_id = pg_temp.s(702, 0) and b.member_id = pg_temp.u(203)), 'session_entitlement true',
  'her membership covers the place and has no classes to count down');
select is(pg_temp.f(pg_temp.book(4, 1003, pg_temp.s(702, 0)), 'state'), 'booked', 'Theo books it');
select is(pg_temp.left_on(4), 0, 'his trial goes from 1 to 0');
select is(pg_temp.f(pg_temp.book(4, 1004, pg_temp.s(701, 0)), 'state'), 'DKO03 nothing_to_take', 'and pays for no second class');
select is(pg_temp.f(pg_temp.book(5, 1005, pg_temp.s(702, 0)), 'state'), 'DKO03 nothing_to_take', 'Nora has nothing that pays');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(205)), 0, 'and holds no place');
select is(pg_temp.f(pg_temp.cancel(2, 1006, pg_temp.s(702, 0)), 'late'), 'false', 'Camille cancels in time');
select is(pg_temp.left_on(2), 10, 'and her pass goes from 9 back to 10');
select is(pg_temp.f(pg_temp.book(2, 1007, pg_temp.s(704, 0)), 'state'), 'booked', 'she books the free class');
select is(pg_temp.f(pg_temp.run_as(2, format('select public.book_course_once(%L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(1008), pg_temp.u(601), pg_temp.u(202))), 'sessions'), '2', 'and the course, both of its sessions');
select is(pg_temp.left_on(2), 10, 'neither takes anything from her pass');

-- ── a new price of the service ──
-- on the second Yin class one person waits, who could be given a place that is then paid for; a class of Ben's began an
-- hour ago without a price; a massage was agreed at 50.00
insert into public.session_bookings (workspace_id, session_id, member_id, state, waiting_position) values
  (pg_temp.u(101), pg_temp.s(702, 1), pg_temp.u(205), 'waiting', 1);
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency) values
  (pg_temp.u(751), pg_temp.u(101), pg_temp.u(302), pg_temp.u(502), pg_temp.u(402), now() - interval '1 hour', now(), 12, 'single',
   'scheduled', null, null),
  (pg_temp.u(752), pg_temp.u(101), pg_temp.u(305), pg_temp.u(502), pg_temp.u(402), pg_temp.at(3, '10:00'), pg_temp.at(3, '11:00'), 1,
   'appointment', 'scheduled', 5000, 'EUR');
select is(pg_temp.reprice(302, 2200), '2200', 'the Yin class costs 22.00 from now on');
select is(pg_temp.price(pg_temp.s(702, 0)), '2000 EUR', 'a booked session keeps the price it was booked at');
select is(pg_temp.price(pg_temp.s(702, 1)), '2000 EUR', 'so does one somebody waits for');
select is(pg_temp.price(pg_temp.s(702, 2)), '2200 EUR', 'one nobody booked follows at once');
select is(pg_temp.price(pg_temp.u(751)), 'no price -', 'one that has begun gets no price');
select is(pg_temp.price(pg_temp.s(701, 0)), '1800 EUR', 'and another service''s sessions keep theirs');
select is(pg_temp.reprice(305, 7000), '7000', 'the massage costs 70.00 from now on');
select is(pg_temp.price(pg_temp.u(752)), '5000 EUR', 'an appointment already agreed keeps its price');
select is(pg_temp.reprice(303, 9500), '9500', 'the course costs 95.00 from now on');
select is(pg_temp.price(pg_temp.s(703, 1)), 'no price -', 'and its sessions still have no price');
do $$ begin perform pg_temp.generate(702); end $$;
select is(pg_temp.price(pg_temp.s(702, 0)) || ', ' || pg_temp.price(pg_temp.s(702, 1)), '2000 EUR, 2000 EUR',
  'the timetable made again resets no price somebody booked at');
-- both let go: the class keeps showing and asking 20.00 until the timetable is made again, then it follows
do $$ begin
  perform pg_temp.cancel(3, 1010, pg_temp.s(702, 0));
  perform pg_temp.cancel(4, 1011, pg_temp.s(702, 0));
end $$;
select is(pg_temp.left_on(4), 1, 'Theo''s trial comes back too');
select is(pg_temp.price(pg_temp.s(702, 0)), '2000 EUR', 'with its last booking cancelled a class still asks what it shows');
do $$ begin perform pg_temp.generate(702); end $$;
select is(pg_temp.price(pg_temp.s(702, 0)), '2200 EUR', 'and follows its service when the timetable is next made');

-- ── what was booked before a class had a price ──
-- as the sessions were before the change: two without a price, the first one booked as free
insert into public.session_bookings (workspace_id, session_id, member_id, state) values
  (pg_temp.u(101), pg_temp.s(701, 0), pg_temp.u(205), 'booked');
update public.sessions set offered_price_minor = null, currency = null where id in (pg_temp.s(701, 0), pg_temp.s(701, 1));
select is(public.session_prices_follow(pg_temp.u(101), pg_temp.u(301)), 1, 'the step over the sessions already there prices one');
select is(pg_temp.price(pg_temp.s(701, 0)), 'no price -', 'a place booked as free is owed nothing afterwards');
select is(pg_temp.price(pg_temp.s(701, 1)), '1800 EUR', 'the class nobody booked has its price');
select is(public.session_prices_follow(pg_temp.u(101), pg_temp.u(301)), 0, 'and a second run finds nothing to do');
select is(public.session_prices_follow(pg_temp.u(101), pg_temp.u(305)), 0, 'an appointment''s service has nothing to follow');

-- ── a price is never refused for a session's sake ──
delete from public.session_practitioner_services where practitioner_id = pg_temp.u(501) and service_id = pg_temp.u(301);
select is(pg_temp.reprice(301, 0), '0', 'Ana no longer gives Vinyasa; the price of Vinyasa is still changed');
select is(pg_temp.price(pg_temp.s(701, 1)), 'no price -', 'and a class at 0 is free again');
select throws_ok(format('update public.sessions set capacity = 11 where id = %L', pg_temp.s(701, 1)), 'DKO01', null,
  'while the session itself is still held to its rules');

-- ── the same places for everybody ──
-- five places: one person in the room, one booked, one held, one offered; one cancelled, one absent and one waiting count for nothing
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state) values
  (pg_temp.u(761), pg_temp.u(101), pg_temp.u(304), pg_temp.u(502), pg_temp.u(402), pg_temp.at(4, '10:00'), pg_temp.at(4, '11:00'), 5,
   'single', 'scheduled');
insert into public.session_bookings (workspace_id, session_id, member_id, state, checked_in_at, checked_in_via, held_until, offered_until,
                                     cancelled_at, waiting_position)
select pg_temp.u(101), pg_temp.u(761), pg_temp.u(200 + n), st, case st when 'attended' then now() end, case st when 'attended' then 'roster' end,
       case st when 'held' then now() + interval '1 hour' end, case st when 'offered' then now() + interval '1 hour' end,
       case st when 'cancelled' then now() end, case st when 'waiting' then 1 end
  from (values (2, 'attended'), (3, 'booked'), (4, 'held'), (5, 'offered'), (6, 'cancelled'), (7, 'no_show'), (8, 'waiting')) v(n, st);
create function pg_temp.feed_left() returns text language sql as $f$
  select pg_temp.run_as(1, format('select i ->> %L from jsonb_array_elements(public.class_feed_v1(%L) -> %L) i where i ->> %L = %L',
    'left', pg_temp.u(101), 'items', 'id', pg_temp.u(761)))
$f$;
create function pg_temp.places_taken() returns text language sql as $f$
  select pg_temp.run_as(2, format('select taken::text from public.session_places_v1(%L, %L, %L) where session_id = %L',
    pg_temp.u(101), pg_temp.at(4, '00:00'), pg_temp.at(5, '00:00'), pg_temp.u(761)))
$f$;
select is(public.session_places_taken(pg_temp.u(761)), 4, 'four of five places are taken');
select is(pg_temp.places_taken(), '4', 'the booking page counts four');
select is(pg_temp.feed_left(), '1', 'the directory shows one left');
select is(pg_temp.f(pg_temp.book(9, 1020, pg_temp.u(761)), 'state'), 'booked', 'and one is what a booking still gets');
select is(pg_temp.f(pg_temp.book(10, 1021, pg_temp.u(761)), 'state'), 'waiting', 'the next person waits');
select is(pg_temp.feed_left(), '0', 'with none left to show');
select is(public.session_promote_first(pg_temp.u(101), pg_temp.u(761)), null, 'nobody is moved up into the place of a person in the room');
update public.sessions set capacity = 4 where id = pg_temp.u(761);
select is(pg_temp.feed_left(), '0', 'a class made smaller than its bookings never shows less than none');
update public.session_bookings set state = 'cancelled', held_until = null, cancelled_at = now() where session_id = pg_temp.u(761) and state in ('booked', 'held');
select isnt(public.session_promote_first(pg_temp.u(101), pg_temp.u(761)), null, 'a freed place goes to the first person waiting');

-- ── who may call what ──
select is((select count(*)::int from unnest(array['public.session_places_taken(uuid)', 'public.session_prices_follow(uuid, uuid, uuid)',
                                                 'public.sessions_follow_service_price()']) f, unnest(array['anon', 'authenticated']) r
            where has_function_privilege(r, f, 'execute')), 0, 'the helpers are called by the server only');

select * from finish();
rollback;
