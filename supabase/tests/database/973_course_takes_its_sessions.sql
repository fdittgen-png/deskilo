-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A weekly entry changed from a class to a course, or back, takes its sessions still to come with it: all of them are in the
-- course, without a price of their own, and booking the course books each; back as a class they cost what the service costs.
-- A booked session follows the answer the person gives (keep, move, cancel), one that has begun stays as it was, and the
-- timetable made again changes nothing. Rolled back.
begin;
select plan(44);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009731' || lpad(n::text, 4, '0'))::uuid;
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
$f$;create function pg_temp.generate(p_entry int) returns jsonb language sql as $f$
  select public.session_generate(e.id, public.session_horizon(e.workspace_id)) from public.session_timetable_entries e
   where e.id = pg_temp.u(p_entry)
$f$;
-- the owner saves the entry [p_entry] as [p_service] of the course [p_series] (null: a class), the booked sessions as answered
create function pg_temp.turn(p_entry int, p_service int, p_series int, p_booked text) returns jsonb language plpgsql as $f$
declare v text;
begin
  select pg_temp.run_as(1, format('select public.session_entry_save(%L, %L, %s, %L, %L)::text', e.workspace_id, e.id, e.revision,
           to_jsonb(e) || jsonb_build_object('service_id', pg_temp.u(p_service), 'course_series_id', pg_temp.u(p_series)), p_booked))
    into v from public.session_timetable_entries e where e.id = pg_temp.u(p_entry);
  return case when v like '{%' then v::jsonb -> 'sessions' else jsonb_build_object('error', v) end;
end $f$;
-- the scheduled sessions of an entry: how many are in the course [p_series], how many have no price, how many there are
create function pg_temp.counted(p_entry int, p_series int) returns text language sql stable as $f$
  select count(*) filter (where course_series_id = pg_temp.u(p_series)) || ' in it, '
         || count(*) filter (where offered_price_minor is null) || ' free of a price, ' || count(*) || ' in all'
    from public.sessions where entry_id = pg_temp.u(p_entry) and state = 'scheduled'
$f$;
create function pg_temp.course_of(p_session uuid) returns text language sql stable as $f$
  select coalesce((select title from public.session_course_series c where c.id = s.course_series_id), 'no course')
    from public.sessions s where s.id = p_session
$f$;
create function pg_temp.booking_of(n int, p_session uuid) returns text language sql stable as $f$
  select state from public.session_bookings where session_id = p_session and member_id = pg_temp.u(200 + n)
$f$;
create function pg_temp.book_course(n int, p_req int, p_series int) returns text language sql as $f$
  select pg_temp.f(pg_temp.run_as(n, format('select public.book_course_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.u(p_series), pg_temp.u(200 + n))), 'sessions')
$f$;
-- where every session of the business lies in its table, and what it holds: the same text means that nothing was written
create function pg_temp.written() returns text language sql stable as $f$
  select md5(string_agg(s.ctid::text || to_jsonb(s)::text, '|' order by s.id)) from public.sessions s
   where s.workspace_id = pg_temp.u(101)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'coursetakes9731-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Studio Course', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true}', '{"member": ["makeReservations"]}');
-- 201 the owner; 202 Camille with a pass of ten; 203 Lena and 204 Theo with nothing
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(101), pg_temp.u(n), n = 1, n = 1, 'active', '2026-01-01' from generate_series(1, 4) n;
-- booked from sixty days ahead: a whole course of four weeks can be booked today
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery, session_opens_days) values
  (pg_temp.u(301), pg_temp.u(101), 'Vinyasa', 1800, 60, 'class', 12, 'on_site', 60),
  (pg_temp.u(303), pg_temp.u(101), 'Beginners'' course', 9000, 60, 'course', 12, 'on_site', 60);
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 303]) s;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(service), title, 4
  from (values (601, 301, 'Vinyasa in four'), (602, 303, 'Beginners'), (603, 303, 'Kept'), (604, 303, 'Moved'),
               (605, 303, 'Let go'), (606, 303, 'Begun')) v(n, service, title);
-- every entry is given weekly: five from in three days on by Ana, one by Ben that began a moment ago today
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, weekday,
  starts_local, duration_minutes, capacity, valid_from)
select pg_temp.u(e), pg_temp.u(101), pg_temp.u(svc), pg_temp.u(501), pg_temp.u(401), pg_temp.u(series),
       extract(isodow from d.day)::int, t::time, 60, 12, d.day
  from (values (701, 301, null, '08:00'), (702, 303, 602, '10:00'), (703, 301, null, '12:00'), (704, 301, null, '14:00'),
               (705, 301, null, '16:00')) v(e, svc, series, t),
       (select (now() at time zone 'Europe/Paris')::date + 3 as day) d;
insert into public.session_timetable_entries (id, workspace_id, service_id, practitioner_id, room_id, weekday, starts_local,
  duration_minutes, capacity, valid_from)
select pg_temp.u(706), pg_temp.u(101), pg_temp.u(301), pg_temp.u(502), pg_temp.u(402), extract(isodow from t.at)::int,
       date_trunc('minute', t.at)::time, 60, 12, t.at::date
  from (select now() at time zone 'Europe/Paris' as at) t;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, quota_period, quota, validity_days,
                                                 category_ids, price_minor, currency) values
  (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, null, null, 180, '{}', 16000, 'EUR');
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
select pg_temp.u(952), pg_temp.u(101), pg_temp.u(202), p.id,
       jsonb_build_object('kind', p.kind, 'name', p.name, 'sessions', p.sessions, 'quota_period', p.quota_period, 'quota', p.quota,
                          'validity_days', p.validity_days, 'category_ids', to_jsonb(p.category_ids)),
       p.sessions, public.workspace_today(pg_temp.u(101)) - 1, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant',
       pg_temp.u(201), 'welcome'
  from public.session_entitlement_products p where p.id = pg_temp.u(901);
do $$ begin perform pg_temp.generate(e) from generate_series(701, 705) e; end $$;
-- the last one was planned while its hour was still to come: two minutes ago
do $$ begin
  perform set_config('deskilo.clock', pg_temp.u(101) || '=' || extract(epoch from now() - interval '2 minutes') || '|', true);
  perform pg_temp.generate(706);
  perform set_config('deskilo.clock', '', true);
end $$;

-- ── a class becomes a course ──
select is(pg_temp.price(pg_temp.s(701, 0)) || ', ' || pg_temp.course_of(pg_temp.s(701, 0)), '1800 EUR, no course',
  'a class of the timetable has a price and no course');
select is(pg_temp.turn(701, 301, 601, 'keep') ->> 'changed', '4', 'made a course of four: its four sessions change, the course alone');
select is(pg_temp.counted(701, 601), '4 in it, 4 free of a price, 4 in all', 'all four are in the course and none keeps the price of a class');
select is(pg_temp.book_course(3, 1001, 601), '4', 'booking the course books four');
do $$ begin perform set_config('t.written', pg_temp.written(), true); end $$;
select is(pg_temp.generate(701) ->> 'changed', '0', 'the timetable made again changes none');
select is(pg_temp.written(), current_setting('t.written'), 'and writes no session');

-- ── a course becomes a class ──
select is(pg_temp.counted(702, 602), '4 in it, 4 free of a price, 4 in all', 'a course of four, its sessions without a price');
select is(pg_temp.turn(702, 301, null, 'keep') ->> 'changed', '4', 'made a weekly class: its four sessions change');
select is((select bool_and(course_series_id is null and offered_price_minor = 1800 and currency = 'EUR') || ' ' || (count(*) >= 4)
             from public.sessions where entry_id = pg_temp.u(702) and state = 'scheduled'), 'true true',
  'every session has left the course and costs what the class costs');
do $$ begin perform set_config('t.written', pg_temp.written(), true); end $$;
select is(pg_temp.generate(702) ->> 'changed', '0', 'the timetable made again changes none');
select is(pg_temp.written(), current_setting('t.written'), 'and writes no session');

-- ── one session is booked and paid as a class ──
select is(pg_temp.f(pg_temp.book(2, 1010 + n, pg_temp.s(703 + n, 0)), 'state'), 'booked', 'Camille books class ' || n + 1)
  from generate_series(0, 2) n;
select is(pg_temp.left_on(2), 7, 'and her pass pays for the three');

-- kept
select is(pg_temp.turn(703, 303, 603, 'keep') -> 'affected', to_jsonb(array[pg_temp.s(703, 0)]), 'kept: the booked session is named');
select is(pg_temp.course_of(pg_temp.s(703, 0)) || ', ' || pg_temp.price(pg_temp.s(703, 0)) || ', '
          || pg_temp.booking_of(2, pg_temp.s(703, 0)), 'no course, 1800 EUR, booked', 'and stays the class she booked');
select is(pg_temp.counted(703, 603), '3 in it, 3 free of a price, 4 in all', 'the other three are in the course');

-- moved
select is(pg_temp.turn(704, 303, 604, 'move') -> 'moved', to_jsonb(array[pg_temp.s(704, 0)]), 'moved: the booked session is named');
select is(pg_temp.course_of(pg_temp.s(704, 0)) || ', ' || pg_temp.price(pg_temp.s(704, 0)) || ', '
          || pg_temp.booking_of(2, pg_temp.s(704, 0)), 'Moved, 1800 EUR, booked', 'it is in the course, she keeps her place and what it cost');
select is(pg_temp.counted(704, 604), '4 in it, 3 free of a price, 4 in all', 'with the other three');
select is(pg_temp.left_on(2), 7, 'nothing more is taken from her pass');

-- cancelled
select is(pg_temp.turn(705, 303, 605, 'cancel') -> 'called_off', to_jsonb(array[pg_temp.s(705, 0)]), 'cancelled: the session is named');
select is(pg_temp.course_of(pg_temp.s(705, 0)) || ', ' || pg_temp.price(pg_temp.s(705, 0)) || ', '
          || pg_temp.booking_of(2, pg_temp.s(705, 0)), 'Let go, no price -, cancelled', 'it is in the course without her');
select is(pg_temp.left_on(2), 8, 'and her pass has the class back');
select is(pg_temp.book_course(4, 1020, 605), '4', 'booking that course books four');

-- the timetable made again, and once the kept booking is gone
do $$ begin perform set_config('t.written', pg_temp.written(), true); perform pg_temp.generate(e) from generate_series(703, 705) e; end $$;
select is(pg_temp.written(), current_setting('t.written'), 'the timetable made again writes none of the three');
do $$ begin
  perform pg_temp.cancel(2, 1021, pg_temp.s(703, 0));
  perform pg_temp.cancel(2, 1022, pg_temp.s(704, 0));
  perform pg_temp.generate(e) from generate_series(703, 704) e;
end $$;
select is(pg_temp.counted(703, 603), '4 in it, 4 free of a price, 4 in all', 'once she cancels, the kept session joins the course');
select is(pg_temp.counted(704, 604), '4 in it, 4 free of a price, 4 in all', 'and the moved one loses the price of the class');

-- ── a booked course becomes a class ──
select is(jsonb_array_length(pg_temp.turn(705, 301, null, 'keep') -> 'affected'), 4, 'Theo booked the course: all four are named');
select is(pg_temp.counted(705, 605), '4 in it, 4 free of a price, ' || (select count(*) from public.sessions
            where entry_id = pg_temp.u(705) and state = 'scheduled') || ' in all', 'and stay in it as he booked them');

select is(jsonb_array_length(pg_temp.turn(705, 301, null, 'move') -> 'moved'), 4, 'moved: all four are named');
select is(pg_temp.course_of(pg_temp.s(705, 0)) || ', ' || pg_temp.price(pg_temp.s(705, 0)) || ', '
          || pg_temp.booking_of(4, pg_temp.s(705, 0)), 'no course, no price -, booked', 'they are classes, and he keeps his places as agreed');
select is((select count(*)::int from public.session_bookings b where b.member_id = pg_temp.u(204) and b.state = 'booked'
             and public.session_place_open_minor(b.id) is not null), 0, 'he owes nothing for them');
select is(pg_temp.f(pg_temp.book(2, 1030, pg_temp.s(705, 0)), 'state'), 'DKO08 not_bookable', 'a new booking waits until the class has its price');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(1031),
    pg_temp.s(705, 0), pg_temp.u(202))), 'state'), 'DKO08 not_bookable', 'at the desk too');
do $$ begin
  perform pg_temp.cancel(4, 1032, pg_temp.s(705, 0));
  perform pg_temp.generate(705);
end $$;
select is(pg_temp.price(pg_temp.s(705, 0)), '1800 EUR', 'once he cancels, the class has its price');
select is(pg_temp.f(pg_temp.book(3, 1033, pg_temp.s(705, 0)), 'state'), 'DKO03 nothing_to_take', 'Lena has nothing that pays it');
select is(pg_temp.f(pg_temp.book(2, 1034, pg_temp.s(705, 0)), 'state'), 'booked', 'Camille books it');
select is(pg_temp.left_on(2), 9, 'from her pass');
-- a class that was never in a course and was booked while it was free is booked as before
do $$ begin
  update public.sessions set offered_price_minor = null, currency = null where id = pg_temp.s(702, 0);
  insert into public.session_bookings (workspace_id, session_id, member_id, state) values
    (pg_temp.u(101), pg_temp.s(702, 0), pg_temp.u(204), 'booked');
end $$;
select is(pg_temp.f(pg_temp.book(3, 1035, pg_temp.s(702, 0)), 'state'), 'booked', 'and one never in a course is booked as before');

-- ── a session that has begun ──
select is(pg_temp.turn(706, 303, 606, 'keep') ->> 'error', null, 'a class given today becomes a course');
select is(pg_temp.course_of((select id from public.sessions where entry_id = pg_temp.u(706) order by recurrence_date limit 1)), 'no course',
  'the session that has begun stays a class');
select is((select count(*)::int from public.sessions where entry_id = pg_temp.u(706) and course_series_id = pg_temp.u(606)
             and state = 'scheduled'), 3, 'the three still to come are in the course');

select * from finish();
rollback;
