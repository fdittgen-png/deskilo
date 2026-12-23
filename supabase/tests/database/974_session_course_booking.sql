-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A course is set up with its timetable entry, booked whole, owed once, settled by one invoice and cancelled by the rules of
-- a class. A direct booking and an accepted request leave the same enrolment, bookings and open amount. Rolled back.
-- What a race would be: two people for the last place of an evening (the session's lock gives it to one, and the other
-- course is refused whole), and one person booking a course twice or settling it from two of its evenings at once (the
-- person's lock lets one in, the other reads what the first left). Every path takes its locks in one order: the person, the
-- sessions, the bookings, the enrolment.
begin;
select plan(135);

-- the helpers are volatile, so that a call in an assertion reads what the call before it in the same assertion wrote
create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009741' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its detail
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
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.')
              when p like 'ERR % {%' then split_part(p, ' ', 2) || ' ' || (substr(p, position('{' in p))::jsonb ->> 'reason')
              else p end
$f$;
-- the field [k] of a refusal's detail
create function pg_temp.d(p text, k text) returns text language sql immutable as $f$
  select case when p like 'ERR % {%' then substr(p, position('{' in p))::jsonb ->> k else p end
$f$;
-- the course called [p_title], its n-th evening, and what [p_member] has in it
create function pg_temp.c(p_title text) returns uuid language sql as $f$
  select id from public.session_course_series where workspace_id = pg_temp.u(101) and title = p_title
$f$;
create function pg_temp.s(p_title text, n int) returns uuid language sql as $f$
  select id from public.sessions where course_series_id = pg_temp.c(p_title) order by starts_at offset n - 1 limit 1
$f$;
create function pg_temp.b(p_title text, n int, p_member int) returns uuid language sql as $f$
  select id from public.session_bookings where session_id = pg_temp.s(p_title, n) and member_id = pg_temp.u(p_member)
   order by (state <> 'cancelled') desc, created_datetime desc limit 1
$f$;
create function pg_temp.en(p_title text, p_member int) returns public.session_enrolments language sql as $f$
  select e from public.session_enrolments e where e.course_series_id = pg_temp.c(p_title) and e.member_id = pg_temp.u(p_member)
   order by (e.state = 'active') desc, e.created_datetime desc limit 1
$f$;
-- the owner puts service [p_service] on the timetable as [p_course], weekly from [p_day] days on at [p_time]
create function pg_temp.entry(p_service int, p_time text, p_day int default 3) returns jsonb language sql as $f$
  select jsonb_build_object('service_id', pg_temp.u(p_service), 'practitioner_id', pg_temp.u(501), 'room_id', pg_temp.u(401), 'weekday', extract(isodow from d.day)::int,
           'starts_local', p_time, 'duration_minutes', 50, 'capacity', 12, 'valid_from', d.day)
    from (select (now() at time zone 'Europe/Paris')::date + p_day as day) d
$f$;
create function pg_temp.make(p_service int, p_course jsonb, p_time text, p_day int default 3) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101),
    pg_temp.entry(p_service, p_time, p_day) || jsonb_build_object('course', p_course)))
$f$;
-- the entry of the course [p_title] saved again with [p_change] laid over it, the booked sessions as answered
create function pg_temp.change(p_title text, p_change jsonb, p_booked text default 'keep') returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_entry_save(%L, %L, %s, %L, %L)::text', t.workspace_id, t.id, t.revision,
           to_jsonb(t) || p_change, p_booked)) from public.session_timetable_entries t where t.course_series_id = pg_temp.c(p_title)
$f$;
create function pg_temp.book(n int, p_req int, p_title text, p_member int, p_agreed int default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_course_book_v1(%L, %L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    pg_temp.c(p_title), pg_temp.u(p_member), p_agreed))
$f$;
create function pg_temp.one(n int, p_req int, p_session uuid, p_member int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.book_session_once(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_session,
    pg_temp.u(p_member)))
$f$;
create function pg_temp.cancel(n int, p_req int, p_title text, p_member int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_course_cancel_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    (pg_temp.en(p_title, p_member)).id))
$f$;
create function pg_temp.give_up(n int, p_req int, p_booking uuid) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.cancel_session_booking(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_booking))
$f$;
create function pg_temp.settle(p_req int, p_booking uuid, p_how text) returns text language sql as $f$
  select pg_temp.run_as(1, format('select public.session_place_settle_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_req),
    p_booking, p_how))
$f$;
create function pg_temp.roster(p_session uuid) returns jsonb language sql as $f$
  select pg_temp.run_as(1, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101), p_session))::jsonb
$f$;
-- the place of [p_member] on the n-th evening, as the owner's roster shows what is paid
create function pg_temp.place(p_title text, n int, p_member int) returns jsonb language sql as $f$
  select p - array['booking_id', 'member_id', 'person', 'state', 'checked_in_at', 'checked_in_via']
    from jsonb_array_elements(pg_temp.roster(pg_temp.s(p_title, n)) -> 'places') p where p ->> 'member_id' = pg_temp.u(p_member)::text
$f$;
-- the open places of the business: how many, and for how much
create function pg_temp.open_places() returns text language sql as $f$
  select pg_temp.run_as(1, format('select coalesce((select places || '' '' || open_minor from public.session_open_places_v1(%L)), ''0 0'')',
    pg_temp.u(101)))
$f$;
-- the live bookings of [p_member] in a course: how many, and how many carry the active enrolment
create function pg_temp.held(p_title text, p_member int) returns text language sql as $f$
  select count(*) || ' ' || count(*) filter (where b.enrolment_id = (pg_temp.en(p_title, p_member)).id)
    from public.session_bookings b join public.sessions s on s.id = b.session_id
   where s.course_series_id = pg_temp.c(p_title) and b.member_id = pg_temp.u(p_member) and b.state in ('booked', 'attended')
$f$;
-- an enrolment in one line: its state, amount, open amount and what a cancellation left
create function pg_temp.standing(p_title text, p_member int) returns text language sql as $f$
  select concat_ws(' ', e.state, coalesce(e.price_minor::text, 'none'), e.currency, 'open',
                   coalesce(public.session_enrolment_open_minor(e.id)::text, 'none'),
                   case when e.state = 'cancelled' then concat_ws(' ', e.cancelled_side, case when e.cancelled_late then 'late' else 'in time' end,
                                                                  case when e.price_kept then 'kept' else 'let go' end) end)
    from (select (pg_temp.en(p_title, p_member)).*) e
$f$;
create function pg_temp.invoices() returns text language sql as $f$
  select count(*) filter (where credit_of_invoice_id is null) || ' ' || count(*) filter (where credit_of_invoice_id is not null) || ' '
         || coalesce(sum(total_cents) filter (where credit_of_invoice_id is not null), 0)
    from public.invoices where workspace_id = pg_temp.u(101)
$f$;
create function pg_temp.left_on(p_member int) returns int language sql as $f$
  select sessions_left from public.session_entitlements where member_id = pg_temp.u(p_member) and unit = 'session'
$f$;
-- the courses as person [n] reads them for [p_member] (null: themselves), and the one called [p_title]
create function pg_temp.courses(n int, p_member int default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_courses_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(p_member)))
$f$;
create function pg_temp.course(n int, p_title text, p_member int default null) returns jsonb language sql as $f$
  select c from jsonb_array_elements(pg_temp.courses(n, p_member)::jsonb) c where c ->> 'title' = p_title
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille with a pass of ten; 3 Lena, 4 Theo and 5 Nora with nothing; 6 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'coursebook9741-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Course Book', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true, "sessionRequests": true}',
   '{"member": ["makeReservations"]}', 'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 6), 'active',
       '2026-01-01' from generate_series(1, 6) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
-- 303 a course at 90.00 booked from sixty days ahead; 304 a free one; 305 one a late cancellation costs nothing; 306 on request
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery,
                             session_opens_days, session_late_cost, session_join) values
  (pg_temp.u(301), pg_temp.u(101), 'Vinyasa', 2000, pg_temp.u(601), 50, 'class', 12, 'on_site', null, null, null),
  (pg_temp.u(303), pg_temp.u(101), 'Yoga course', 9000, pg_temp.u(601), 50, 'course', 12, 'on_site', 60, null, null),
  (pg_temp.u(304), pg_temp.u(101), 'Open evenings', 0, pg_temp.u(601), 50, 'course', 12, 'on_site', 60, null, null),
  (pg_temp.u(305), pg_temp.u(101), 'Easy course', 9000, pg_temp.u(601), 50, 'course', 12, 'on_site', null, 'nothing', null),
  (pg_temp.u(306), pg_temp.u(101), 'Asked course', 9000, pg_temp.u(601), 50, 'course', 12, 'on_site', 60, null, 'request');
insert into public.session_practitioners (id, workspace_id, display_name) values (pg_temp.u(501), pg_temp.u(101), 'Ana'),
  (pg_temp.u(502), pg_temp.u(101), 'Ben');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502]) p, unnest(array[301, 303, 304, 305, 306]) s;
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Ten classes', 10, 180, '{}', 16000, 'EUR');
insert into public.session_entitlements (workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason)
values (pg_temp.u(101), pg_temp.u(202), pg_temp.u(901),
        '{"kind": "session_pass", "name": "Ten classes", "sessions": 10, "category_ids": []}', 10,
        public.workspace_today(pg_temp.u(101)) - 10, public.workspace_today(pg_temp.u(101)) + 60, 'active', 'grant',
        pg_temp.u(201), 'welcome');

-- ── a course is set up with its timetable entry ──
select is(pg_temp.f(pg_temp.make(303, '{"title": "Twenty", "occurrences": 20}', '06:00'), 'sessions.made'), '20',
  'a course of twenty weeks is made whole at once');
select is((select title || ' ' || occurrences || ' ' || coalesce(price_minor::text, 'price of the service') from public.session_course_series
            where id = pg_temp.c('Twenty')), 'Twenty 20 price of the service', 'with its title, its evenings and no price of its own');
select ok((select max(s.starts_at)::date > public.session_horizon(pg_temp.u(101)) from public.sessions s
            where s.course_series_id = pg_temp.c('Twenty')), 'its last evenings lie further ahead than the weekly classes are made');
do $$ begin perform public.session_generate_ahead(); end $$;
select is((select count(*) || ' ' || count(*) filter (where state = 'scheduled') from public.sessions where course_series_id = pg_temp.c('Twenty')),
  '20 20', 'the daily run makes none twice and takes none away');
select is(pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101), pg_temp.entry(303, '07:00'))),
  'ERR DKO01 course_series_required', 'a course without its title and number of evenings is refused as before');
select is(pg_temp.make(303, v.course::jsonb, '07:00'), 'ERR DKO01 ' || v.detail, 'refused: ' || v.course)
  from (values ('{"title": " ", "occurrences": 4}', 'course_title'), ('{"title": "A", "occurrences": 0}', 'course_occurrences'),
               ('{"title": "A", "occurrences": 201}', 'course_occurrences'), ('{"title": "A", "occurrences": "four"}', 'course_occurrences'),
               ('{"title": "A", "occurrences": 4, "price_minor": -1}', 'course_price'), ('["A"]', 'course_malformed')) v(course, detail);
select is(pg_temp.make(301, '{"title": "A", "occurrences": 4}', '07:00'), 'ERR DKO01 course_not_offered', 'a class carries no course');
select matches(pg_temp.run_as(3, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101),
    pg_temp.entry(303, '07:00') || '{"course": {"title": "Mine", "occurrences": 4}}')), '^ERR DKN01', 'a member puts no course on the timetable');
select is(pg_temp.f(pg_temp.change('Twenty', '{"course": {"title": "Twenty", "occurrences": 18, "price_minor": 15000}}'), 'sessions.cancelled'), '2',
  'made shorter, its last two evenings go');
select is((select count(*) || ' ' || count(distinct s.course_series_id) from public.sessions s join public.session_timetable_entries t on t.id = s.entry_id
            where t.course_series_id = pg_temp.c('Twenty') and s.state = 'scheduled'), '18 1', 'and it is the same course, of eighteen');
select is(pg_temp.change('Twenty', jsonb_build_object('service_id', pg_temp.u(305))), 'ERR DKO01 course_series_unknown',
  'a course belongs to its service');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(307), pg_temp.u(102), 'Elsewhere', 9000, 50, 'course', 12, 'on_site');
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
  (pg_temp.u(801), pg_temp.u(102), pg_temp.u(307), 'Elsewhere', 4);
select is(pg_temp.run_as(1, format('select public.session_entry_save(%L, null, null, %L)::text', pg_temp.u(101),
    pg_temp.entry(303, '07:00') || jsonb_build_object('course_series_id', pg_temp.u(801)))), 'ERR DKO01 course_series_unknown',
  'and to its business');
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_change_set_publish(%L, %L, 1, %L)::text', pg_temp.u(101),
    pg_temp.f(pg_temp.run_as(1, format('select public.session_change_set_save(%L, null, null, %L, %L)::text', pg_temp.u(101), 'Next term',
      jsonb_build_array(jsonb_build_object('kind', 'entry', 'entry',
        pg_temp.entry(303, '07:00') || '{"course": {"title": "Drafted", "occurrences": 3}}')))), 'set_id'), pg_temp.u(1000))), 'applied.0.position'),
  '1', 'a draft carries a course too');
select is((select count(*)::int from public.sessions where course_series_id = pg_temp.c('Drafted')), 3, 'and makes it when it is published');
do $$ begin
  insert into public.closure_days (workspace_id, day) values (pg_temp.u(101), (now() at time zone 'Europe/Paris')::date + 10);
  perform pg_temp.make(303, '{"title": "Closed week", "occurrences": 4}', '08:00');
end $$;
select is((select count(*) || ' ' || max(recurrence_date) - min(recurrence_date) from public.sessions
            where course_series_id = pg_temp.c('Closed week') and state = 'scheduled'), '4 28', 'a closed day is stepped over, not lost');
delete from public.closure_days where workspace_id = pg_temp.u(101);

-- ── booked whole ──
insert into public.setting_values (scope, workspace_id, key, value) values
  ('workspace', pg_temp.u(101), 'sessions.max_places_per_person', '2'::jsonb);
select is(pg_temp.book(3, 1010, 'Twenty', 203, 9000) , 'ERR DKO08 ' || jsonb_build_object('reason', 'price_changed', 'price_minor', 15000,
  'currency', 'EUR')::text, 'Lena saw 90.00: she is told that the course costs 150.00 now');
select is(pg_temp.book(3, 1011, 'Twenty', 203, 15000)::jsonb - array['enrolment_id', 'first_starts_at', 'cancel_deadline'],
  '{"sessions": 18, "price_minor": 15000, "currency": "EUR", "open_minor": 15000, "replayed": false}'::jsonb,
  'she books all eighteen evenings at 150.00, although one is booked sixty days ahead and a person holds two places');
select is(pg_temp.held('Twenty', 203) || ', ' || pg_temp.standing('Twenty', 203), '18 18, active 15000 EUR open 15000', 'one enrolment, open once');
select is((select first_starts_at = (select starts_at from public.sessions where id = pg_temp.s('Twenty', 1))
             and cancel_deadline = first_starts_at - interval '12 hours' and rule_version is not null
             from public.session_enrolments where id = (pg_temp.en('Twenty', 203)).id), true, 'its deadline is that of the first evening');
select is(pg_temp.f(pg_temp.book(3, 1011, 'Twenty', 203, 15000), 'replayed') || ' ' || pg_temp.f(pg_temp.book(3, 1011, 'Twenty', 203, 15000), 'enrolment_id'),
  'true ' || (pg_temp.en('Twenty', 203)).id, 'the answer lost and asked again is the same enrolment');
select is(pg_temp.held('Twenty', 203), '18 18', 'and no more bookings');
select is(pg_temp.book(3, 1011, 'Twenty', 203, 9000), 'ERR DKO10', 'the request holds one amount');
select is(pg_temp.f(pg_temp.book(3, 1012, 'Twenty', 203, 15000), 'x'), 'DKO08 already_booked', 'a second request finds the course booked');
select is(pg_temp.f(pg_temp.book(4, 1013, 'Twenty', 203), 'x'), 'DKO08 not_allowed', 'Theo books for nobody else');
select is(pg_temp.f(pg_temp.book(6, 1014, 'Twenty', 203), 'x'), 'DKO08 not_allowed', 'nor does another business');
select is(pg_temp.run_as(6, format('select public.session_course_book_v1(%L, %L, %L, %L)::text', pg_temp.u(102), pg_temp.u(1015),
  pg_temp.c('Twenty'), pg_temp.u(206))), 'ERR DKO08 {"reason": "not_bookable"}', 'which knows no such course');
select is(pg_temp.run_as(3, format('select public.session_course_enrol_core(%L, %L, %L, null)::text', pg_temp.u(101), pg_temp.c('Twenty'),
  pg_temp.u(203))), 'ERR 42501', 'the step itself is no call of a client');
select is(pg_temp.f(pg_temp.one(1, 1016, pg_temp.s('Drafted', 1), 203), 'state') || ' ' || pg_temp.f(pg_temp.one(1, 1017, pg_temp.s('Drafted', 2), 203), 'x'),
  'booked DKO08 too_many', 'the course counts as one of the two places she may hold');
delete from public.setting_values where workspace_id = pg_temp.u(101) and key = 'sessions.max_places_per_person';

-- the price changes afterwards
do $$ begin perform pg_temp.change('Twenty', '{"course": {"title": "Twenty evenings", "occurrences": 18}}'); end $$;
select is(pg_temp.standing('Twenty evenings', 203), 'active 15000 EUR open 15000', 'a later price of the course changes no enrolment');
select is(pg_temp.f(pg_temp.book(1, 1020, 'Twenty evenings', 204, 9000), 'price_minor'), '9000',
  'the desk books Theo at the price of the service, which the course has again');
select is(pg_temp.change('Twenty evenings', '{"course": {"title": "Twenty evenings", "occurrences": 17}}'), 'ERR DKO01 course_occurrences_held',
  'a course is not made shorter than what is booked');

-- begun already
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
  (pg_temp.u(802), pg_temp.u(101), pg_temp.u(303), 'Begun', 4), (pg_temp.u(803), pg_temp.u(101), pg_temp.u(303), 'Over', 1);
insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity, origin, state)
select pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), pg_temp.u(402), pg_temp.u(v.c), date_trunc('hour', now()) + make_interval(days => v.d),
       date_trunc('hour', now()) + make_interval(days => v.d, mins => 50), 12, 'single', 'scheduled'
  from (values (802, -8), (802, -1), (802, 6), (802, 13), (803, -2)) v(c, d);
select is(pg_temp.f(pg_temp.book(3, 1030, 'Begun', 203), 'sessions') || ' ' || pg_temp.standing('Begun', 203), '2 active 9000 EUR open 9000',
  'a course that has begun: the evenings to come, at the full price');
select is((pg_temp.en('Begun', 203)).first_starts_at, (select starts_at from public.sessions where id = pg_temp.s('Begun', 3)),
  'its first evening is the first one she comes to');
select is(pg_temp.f(pg_temp.book(3, 1031, 'Over', 203), 'x'), 'DKO08 not_bookable', 'a course that is over is not booked');
do $$ begin perform pg_temp.make(305, '{"title": "Later", "occurrences": 2}', '09:00', 30); end $$;
select is(pg_temp.f(pg_temp.book(3, 1032, 'Later', 203), 'x'), 'DKO08 not_open', 'the booking window is judged on the first evening');

-- full
do $$ begin
  perform pg_temp.make(303, '{"title": "Full", "occurrences": 4}', '10:00');
  update public.sessions set capacity = 1 where id = pg_temp.s('Full', 3);
  perform pg_temp.one(1, 1040, pg_temp.s('Full', 3), 205);
end $$;
select is(pg_temp.course(3, 'Full') ->> 'first_full_at', (select to_jsonb(starts_at) #>> '{}' from public.sessions where id = pg_temp.s('Full', 3)),
  'the course says which evening is full');
select set_config('t.full', pg_temp.book(3, 1041, 'Full', 203), true);
select is(pg_temp.f(current_setting('t.full'), 'x') || ' ' || pg_temp.d(current_setting('t.full'), 'starts_at'),
  'DKO08 full ' || (select to_jsonb(starts_at) #>> '{}' from public.sessions where id = pg_temp.s('Full', 3)), 'one full evening refuses the course and is named');
select is((select count(*)::int from public.session_bookings b join public.sessions s on s.id = b.session_id
            where s.course_series_id = pg_temp.c('Full') and b.member_id = pg_temp.u(203)), 0, 'and nothing of it is booked');
select is(pg_temp.f(pg_temp.one(1, 1042, pg_temp.s('Full', 3), 203), 'state'), 'waiting', 'the desk puts her on the waiting list of that evening');
select is(pg_temp.f(pg_temp.book(3, 1043, 'Full', 203), 'x'), 'DKO08 full', 'waiting is no place: the course stays full');
do $$ begin update public.sessions set capacity = 2 where id = pg_temp.s('Full', 3); end $$;
select is(pg_temp.f(pg_temp.book(3, 1044, 'Full', 203), 'sessions') || ' ' || pg_temp.held('Full', 203), '4 4 4', 'with a place free she books the course');
select is((select count(*)::int from public.session_bookings where member_id = pg_temp.u(203) and state = 'waiting'), 0, 'and waits no more');

-- single evenings held before: from a pass, invoiced, open
do $$ begin
  perform pg_temp.make(303, '{"title": "Singles", "occurrences": 4}', '11:00');
  update public.sessions set offered_price_minor = 2000, currency = 'EUR' where course_series_id = pg_temp.c('Singles');
  perform pg_temp.one(1, 1050, pg_temp.s('Singles', 1), 202);
  perform pg_temp.one(1, 1051, pg_temp.s('Singles', 1), 205);
  perform pg_temp.one(1, 1052, pg_temp.s('Singles', 2), 205);
  perform pg_temp.settle(1053, pg_temp.b('Singles', 1, 205), 'invoice');
end $$;
select is(pg_temp.left_on(202) || ' ' || pg_temp.invoices() || ' ' || (pg_temp.place('Singles', 2, 205) ->> 'open_minor'), '9 1 0 0 2000',
  'Camille has one evening from her pass, Nora one invoiced and one open');
select is(pg_temp.course(5, 'Singles') ->> 'deduct_minor', '2000', 'the course says what an evening already invoiced takes off');
select is(pg_temp.book(5, 1054, 'Singles', 205, 9000)::jsonb - array['enrolment_id', 'first_starts_at', 'cancel_deadline'],
  '{"sessions": 4, "price_minor": 7000, "currency": "EUR", "open_minor": 7000, "replayed": false}'::jsonb, 'she books the course: 90.00 less the 20.00 paid');
select is(pg_temp.held('Singles', 205), '4 4', 'her two places are kept and belong to it');
select is(pg_temp.place('Singles', 2, 205), '{"course": "Singles", "currency": "EUR", "paid_by": null, "open_minor": 7000, "pass_held": false}'::jsonb,
  'the open evening owes nothing of its own any more');
select is(pg_temp.f(pg_temp.book(2, 1055, 'Singles', 202), 'price_minor') || ' ' || pg_temp.left_on(202) || ' ' || pg_temp.held('Singles', 202), '9000 10 4 4',
  'Camille''s evening goes back to her pass and she owes the course');
do $$ begin
  perform pg_temp.make(303, '{"title": "Cheap", "occurrences": 2, "price_minor": 1500}', '12:00');
  update public.sessions set offered_price_minor = 2000, currency = 'EUR' where course_series_id = pg_temp.c('Cheap');
  perform pg_temp.one(1, 1056, pg_temp.s('Cheap', 1), 205);
  perform pg_temp.settle(1057, pg_temp.b('Cheap', 1, 205), 'invoice');
end $$;
select is(pg_temp.f(pg_temp.book(5, 1058, 'Cheap', 205), 'price_minor') || ' ' || pg_temp.standing('Cheap', 205), '0 active 0 EUR open none',
  'never less than nothing');

-- a free course, and a course free of itself
do $$ begin perform pg_temp.make(304, '{"title": "Free", "occurrences": 2}', '13:00'); end $$;
select is(pg_temp.f(pg_temp.book(3, 1060, 'Free', 203, 0), 'sessions') || ' ' || pg_temp.standing('Free', 203), '2 active 0 EUR open none',
  'a course without a price is booked and owes nothing');
select is(pg_temp.f(pg_temp.settle(1061, pg_temp.b('Free', 1, 203), 'invoice'), 'x'), 'DKO14 nothing_open', 'and is never charged');

-- an offered place, a clash
do $$ begin
  perform pg_temp.make(303, '{"title": "Offered", "occurrences": 2}', '14:00');
  insert into public.session_bookings (workspace_id, session_id, member_id, state, offered_until) values
    (pg_temp.u(101), pg_temp.s('Offered', 1), pg_temp.u(203), 'offered', now() + interval '1 hour'),
    (pg_temp.u(101), pg_temp.s('Offered', 1), pg_temp.u(204), 'offered', now() + interval '1 hour');
end $$;
select is(pg_temp.f(pg_temp.one(3, 1070, pg_temp.s('Offered', 1), 203), 'state'), 'booked', 'an evening offered from a waiting list is still taken alone');
select is(pg_temp.f(pg_temp.book(4, 1071, 'Offered', 204), 'sessions') || ' ' || pg_temp.held('Offered', 204), '2 2 2', 'or taken with the course');

do $$ begin
  perform pg_temp.make(303, '{"title": "Expired", "occurrences": 3}', '14:00', 4);
  insert into public.session_bookings (workspace_id, session_id, member_id, state, offered_until) values
    (pg_temp.u(101), pg_temp.s('Expired', 2), pg_temp.u(204), 'offered', now() - interval '1 minute');
end $$;
select is(pg_temp.book(4, 1072, 'Expired', 204), 'ERR DKO08 ' || (select jsonb_build_object('reason', 'offer_expired', 'starts_at', starts_at)
  from public.sessions where id = pg_temp.s('Expired', 2))::text, 'an offer that has expired refuses the course, with its date');
select is((select count(*) from public.session_enrolments where course_series_id = pg_temp.c('Expired')) || ' ' || pg_temp.held('Expired', 204), '0 0 0',
  'and leaves no enrolment and no place');
select is((select state || ' ' || (enrolment_id is null) from public.session_bookings where id = pg_temp.b('Expired', 2, 204)), 'offered true',
  'the offer is left as it was');

-- ── an evening is booked with its course ──
select set_config('t.only', pg_temp.one(4, 1080, pg_temp.s('Drafted', 1), 204), true);
select is(current_setting('t.only')::text, 'ERR DKO08 ' || jsonb_build_object('reason', 'course_only', 'course', 'Drafted', 'course_series_id',
  pg_temp.c('Drafted'))::text, 'Theo books one evening alone: refused, with the course it belongs to');
select is(pg_temp.f(pg_temp.one(1, 1081, pg_temp.s('Drafted', 1), 204), 'state'), 'booked', 'the desk may book one evening');
do $$ begin
  insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
    (pg_temp.u(804), pg_temp.u(101), pg_temp.u(303), 'Tonight', 1);
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity, origin, state) values
    (pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), pg_temp.u(402), pg_temp.u(804), now() + interval '5 minutes', now() + interval '55 minutes', 12, 'single', 'scheduled');
end $$;
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_walk_in_v1(%L, %L, %L, %L, null)::text', pg_temp.u(101), pg_temp.u(1082),
  pg_temp.s('Tonight', 1), pg_temp.u(204))), 'state'), 'attended', 'and so may the door');

-- ── joined on request ──
do $$ begin perform pg_temp.make(306, '{"title": "Asked", "occurrences": 3}', '15:00'); end $$;
select is(pg_temp.f(pg_temp.book(3, 1090, 'Asked', 203), 'x'), 'DKO08 request_needed', 'a course joined on request is not booked directly');
select is(pg_temp.f(pg_temp.one(3, 1091, pg_temp.s('Asked', 1), 203), 'x'), 'DKO08 request_needed', 'nor is one evening of it');
select is(pg_temp.course(3, 'Asked') ->> 'join_mode', 'request', 'which the course says');
do $$ begin
  perform set_config('t.asked', pg_temp.run_as(3, format('select public.session_join_request_send_v1(%L, %L, null, %L)::text', pg_temp.u(101),
    pg_temp.u(1092), pg_temp.c('Asked'))), true);
end $$;
select is(pg_temp.f(pg_temp.run_as(1, format('select public.session_join_request_decide_v1(%L, %L, %L, true)::text', pg_temp.u(101), pg_temp.u(1093),
  pg_temp.f(current_setting('t.asked'), 'join_request_id'))), 'enrolment_id'), (pg_temp.en('Asked', 203)).id::text, 'accepted, Lena has her enrolment');
select is(pg_temp.f(pg_temp.book(1, 1094, 'Asked', 204), 'sessions'), '3', 'the desk books Theo directly');
select is(pg_temp.held('Asked', 203) || ' ' || pg_temp.standing('Asked', 203), '3 3 active 9000 EUR open 9000', 'the accepted request: three evenings, 90.00 open');
select is((select to_jsonb(a) - k from public.session_enrolments a, lateral (select array['id', 'member_id', 'created_datetime', 'modified_datetime',
             'created_by', 'modified_by', 'recid', 'rec_version'] as k) x where a.id = (pg_temp.en('Asked', 203)).id),
          (select to_jsonb(a) - k from public.session_enrolments a, lateral (select array['id', 'member_id', 'created_datetime', 'modified_datetime',
             'created_by', 'modified_by', 'recid', 'rec_version'] as k) x where a.id = (pg_temp.en('Asked', 204)).id),
  'and the direct booking left the same enrolment');
select is(pg_temp.held('Asked', 204) || ' ' || pg_temp.standing('Asked', 204), '3 3 active 9000 EUR open 9000', 'the same bookings and the same open amount');

-- ── what is open, and one invoice ──
select is(pg_temp.open_places(), (select count(*) || ' ' || sum(public.session_enrolment_open_minor(id)) from public.session_enrolments
            where workspace_id = pg_temp.u(101) and public.session_enrolment_open_minor(id) is not null), 'each open course is counted once');
select is(pg_temp.place('Twenty evenings', 5, 203), '{"course": "Twenty evenings", "currency": "EUR", "paid_by": null, "open_minor": 15000, "pass_held": false}'::jsonb,
  'the roster of the fifth evening shows the course and what is open');
select is(pg_temp.settle(1100, pg_temp.b('Twenty evenings', 3, 203), 'pass'), 'ERR DKO14 {"course": "Twenty evenings", "reason": "course_no_pass"}',
  'a pass pays no course');
select set_config('t.before', pg_temp.invoices(), true), set_config('t.paid', pg_temp.settle(1101, pg_temp.b('Twenty evenings', 3, 203), 'invoice'), true);
select is(pg_temp.f(current_setting('t.paid'), 'paid_by.kind') || ' ' || pg_temp.f(current_setting('t.paid'), 'enrolment_id'),
  'invoice ' || (pg_temp.en('Twenty evenings', 203)).id, 'the desk charges the course from its third evening');
select is((select jsonb_array_length(i.lines) || ' ' || i.total_cents || ' ' || (i.vat_totals -> 0 ->> 'net_cents') || ' '
                  || (i.lines::text like '%Twenty evenings%') from public.invoices i
            where i.id = pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id')::uuid), '1 15000 12500 true',
  'one line with the title of the course: 150.00, of which 125.00 net');
select is(pg_temp.f(pg_temp.settle(1101, pg_temp.b('Twenty evenings', 3, 203), 'invoice'), 'paid_by.invoice_id'),
  pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id'), 'asked again it is the same invoice');
select is(pg_temp.f(pg_temp.settle(1102, pg_temp.b('Twenty evenings', 7, 203), 'invoice'), 'paid_by.invoice_id') || ' '
          || pg_temp.f(pg_temp.settle(1102, pg_temp.b('Twenty evenings', 7, 203), 'invoice'), 'replayed'),
  pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id') || ' true', 'and so it is from another evening');
select is(split_part(pg_temp.invoices(), ' ', 1)::int - split_part(current_setting('t.before'), ' ', 1)::int, 1, 'one invoice was issued');
select is(pg_temp.standing('Twenty evenings', 203), 'active 15000 EUR open none', 'nothing is open');
select is(pg_temp.course(3, 'Twenty evenings') #>> '{enrolment,paid_by,number}', (select number from public.invoices
            where id = pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id')::uuid), 'and Lena sees the number of her invoice');
do $$ begin perform pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id'))); end $$;
select is(pg_temp.standing('Twenty evenings', 203), 'active 15000 EUR open 15000', 'the invoice voided, the course is open again');
select isnt(pg_temp.f(pg_temp.settle(1103, pg_temp.b('Twenty evenings', 1, 203), 'invoice'), 'paid_by.invoice_id'),
  pg_temp.f(current_setting('t.paid'), 'paid_by.invoice_id'), 'and is charged by an invoice of its own');

-- ── cancelled ──
select is(pg_temp.f(pg_temp.cancel(4, 1200, 'Twenty evenings', 203), 'x'), 'DKO09 unknown', 'Theo cancels nobody else''s course');
select is(pg_temp.run_as(6, format('select public.session_course_cancel_v1(%L, %L, %L)::text', pg_temp.u(102), pg_temp.u(1201),
  (pg_temp.en('Twenty evenings', 203)).id)), 'ERR DKO09 {"reason": "unknown"}', 'nor does another business');
select is(pg_temp.cancel(4, 1202, 'Twenty evenings', 204)::jsonb - 'enrolment_id', '{"state": "cancelled", "late": false, "side": "person",
  "sessions": 18, "open_minor": null, "currency": "EUR", "credit_open": false, "replayed": false}'::jsonb, 'Theo cancels in time: eighteen places are free');
select is(pg_temp.held('Twenty evenings', 204) || ' ' || pg_temp.standing('Twenty evenings', 204), '0 0 cancelled 9000 EUR open none person in time let go',
  'and he owes nothing');
select is(pg_temp.f(pg_temp.cancel(4, 1202, 'Twenty evenings', 204), 'replayed') || ' ' || pg_temp.f(pg_temp.cancel(4, 1203, 'Twenty evenings', 204), 'state'),
  'true cancelled', 'cancelled again it stays as it is');
select set_config('t.credits', pg_temp.invoices(), true);
select is(pg_temp.f(pg_temp.cancel(3, 1204, 'Twenty evenings', 203), 'credit_open') || ' ' || split_part(pg_temp.invoices(), ' ', 3)::int
          - split_part(current_setting('t.credits'), ' ', 3)::int, 'false -15000', 'Lena, who paid, cancels in time: her invoice is credited whole');
select is(pg_temp.f(pg_temp.book(4, 1205, 'Twenty evenings', 204), 'sessions'), '18', 'a course cancelled may be booked again');

-- after the deadline: what a late cancellation costs decides about the whole amount
do $$ begin
  perform pg_temp.make(303, '{"title": "Late", "occurrences": 3}', '16:00');
  perform pg_temp.make(305, '{"title": "Late, easy", "occurrences": 3}', '17:00');
  perform pg_temp.book(3, 1210, 'Late', 203); perform pg_temp.book(4, 1211, 'Late', 204);
  perform pg_temp.book(3, 1212, 'Late, easy', 203); perform pg_temp.book(4, 1213, 'Late, easy', 204);
  update public.session_enrolments set cancel_deadline = now() - interval '1 minute'
   where course_series_id in (pg_temp.c('Late'), pg_temp.c('Late, easy'));
end $$;
select is(pg_temp.f(pg_temp.cancel(3, 1214, 'Late', 203), 'open_minor') || ' ' || pg_temp.held('Late', 203) || ' ' || pg_temp.standing('Late', 203),
  '9000 0 0 cancelled 9000 EUR open 9000 person late kept', 'cancelled late, the places are free and the amount stays');
select is(pg_temp.f(pg_temp.cancel(3, 1215, 'Late, easy', 203), 'late') || ' ' || pg_temp.standing('Late, easy', 203),
  'true cancelled 9000 EUR open none person late let go', 'nothing is owed where a late cancellation costs nothing');
select is(pg_temp.f(pg_temp.cancel(1, 1216, 'Late', 204), 'side') || ' ' || pg_temp.standing('Late', 204),
  'business cancelled 9000 EUR open none business in time let go', 'cancelled late by the business, nothing is owed');
select is(pg_temp.open_places(), (select count(*) || ' ' || sum(public.session_enrolment_open_minor(id)) from public.session_enrolments
            where workspace_id = pg_temp.u(101) and public.session_enrolment_open_minor(id) is not null), 'what stays owed is still counted once');
select is((select jsonb_agg(o - array['member_id', 'person']) from jsonb_array_elements(pg_temp.roster(pg_temp.s('Late', 1)) -> 'course_owed') o),
  jsonb_build_array(jsonb_build_object('booking_id', pg_temp.b('Late', 1, 203), 'course', 'Late', 'open_minor', 9000, 'currency', 'EUR',
    'paid_by', null, 'pass_held', false)), 'and named on the roster of its first evening, where nobody has the place any more');
select is(pg_temp.course(3, 'Late') #>> '{enrolment,open_minor}', '9000', 'Lena sees it too');
select is(pg_temp.f(pg_temp.settle(1217, pg_temp.b('Late', 1, 203), 'invoice'), 'paid_by.kind') || ' ' || pg_temp.standing('Late', 203),
  'invoice cancelled 9000 EUR open none person late kept', 'the desk settles it by an invoice');

-- after the first evening has begun, and evenings attended
do $$ begin
  update public.sessions set starts_at = starts_at - interval '10 days', ends_at = ends_at - interval '10 days' where id = pg_temp.s('Late, easy', 1);
  update public.session_enrolments set first_starts_at = first_starts_at - interval '10 days' where id = (pg_temp.en('Late, easy', 204)).id;
  update public.session_bookings set state = 'attended' where id = pg_temp.b('Late, easy', 1, 204);
end $$;
select is(pg_temp.f(pg_temp.cancel(4, 1218, 'Late, easy', 204), 'sessions') || ' ' || pg_temp.standing('Late, easy', 204),
  '2 cancelled 9000 EUR open 9000 person late kept', 'once the course has begun, two evenings are free and the amount stays');
select is((select state from public.session_bookings where id = pg_temp.b('Late, easy', 1, 204)), 'attended', 'the evening attended is left as it was');

-- a credit note that cannot be made
do $$ begin
  perform pg_temp.make(303, '{"title": "No credit", "occurrences": 2}', '18:00');
  perform pg_temp.book(3, 1220, 'No credit', 203);
  perform pg_temp.settle(1221, pg_temp.b('No credit', 1, 203), 'invoice');
  -- half of it was credited before, by hand
  perform public.invoice_credit_note_lines_core(pg_temp.u(101), i.id, pg_temp.u(1223),
    jsonb_build_array(jsonb_build_object('line_id', i.lines #>> '{0,commercial,line_id}', 'quantity', '0.5')), m)
    from public.invoices i, public.members m where i.id = (pg_temp.en('No credit', 203)).paid_ref and m.id = pg_temp.u(201);
end $$;
select is(pg_temp.f(pg_temp.cancel(3, 1222, 'No credit', 203), 'credit_open') || ' ' || pg_temp.standing('No credit', 203),
  'true cancelled 9000 EUR open none person in time let go', 'the course is cancelled, and the answer says that the credit note is still to be made');

-- one evening given up, then the last
do $$ begin
  perform pg_temp.make(303, '{"title": "By evening", "occurrences": 3}', '19:00');
  perform pg_temp.book(3, 1230, 'By evening', 203);
  update public.sessions set capacity = 1 where id = pg_temp.s('By evening', 2);
  perform pg_temp.one(1, 1231, pg_temp.s('By evening', 2), 205);
end $$;
select is(pg_temp.f(pg_temp.give_up(3, 1232, pg_temp.b('By evening', 2, 203)), 'state') || ' ' || pg_temp.standing('By evening', 203),
  'cancelled active 9000 EUR open 9000', 'one evening given up changes no amount');
select is((select state from public.session_bookings where id = pg_temp.b('By evening', 2, 205)), 'booked', 'and its place goes to who waited');
do $$ begin
  perform pg_temp.give_up(3, 1233, pg_temp.b('By evening', 1, 203));
  perform pg_temp.give_up(3, 1234, pg_temp.b('By evening', 3, 203));
end $$;
select is(pg_temp.standing('By evening', 203), 'cancelled 9000 EUR open none person in time let go', 'the last one given up cancels the course by the same rule');

-- an invoice deducted from the course is given back with the course: Nora pays one evening, then books the course
create function pg_temp.pair(p_title text, p_req int, p_day int) returns void language plpgsql as $f$
begin
  perform pg_temp.make(303, jsonb_build_object('title', p_title, 'occurrences', 3), '19:30', p_day);
  update public.sessions set offered_price_minor = 2000, currency = 'EUR' where course_series_id = pg_temp.c(p_title);
  perform pg_temp.one(1, p_req, pg_temp.s(p_title, 2), 205);
  perform pg_temp.settle(p_req + 1, pg_temp.b(p_title, 2, 205), 'invoice');
  perform pg_temp.book(5, p_req + 2, p_title, 205);
end $f$;
-- the credit notes made since the last call, and their sum
create function pg_temp.credited() returns text language plpgsql as $f$
declare
  v_before text := coalesce(nullif(current_setting('t.seen', true), ''), '0 0 0');
  v_now text := pg_temp.invoices();
begin
  perform set_config('t.seen', v_now, true);
  return (split_part(v_now, ' ', 2)::int - split_part(v_before, ' ', 2)::int) || ' ' || (split_part(v_now, ' ', 3)::int - split_part(v_before, ' ', 3)::int);
end $f$;
do $$ begin
  update public.workspaces set feature_flags = feature_flags || '{"sessionNotices": true}' where id = pg_temp.u(101);
  perform pg_temp.pair('Pair', 1300, 4); perform pg_temp.pair('Pair off', 1310, 5); perform pg_temp.pair('Pair late', 1320, 6);
  perform pg_temp.pair('Pair by evening', 1330, 7);
  perform pg_temp.credited();
end $$;
select is(pg_temp.standing('Pair', 205) || ' ' || pg_temp.held('Pair', 205), 'active 7000 EUR open 7000 3 3', 'the course is owed less the invoice of the evening');
select is(pg_temp.f(pg_temp.give_up(5, 1340, pg_temp.b('Pair', 2, 205)), 'late') || ' ' || pg_temp.credited() || ' ' || pg_temp.standing('Pair', 205),
  'false 0 0 active 7000 EUR open 7000', 'that evening given up in time: no credit note, and the amount stays');
select is(pg_temp.f(pg_temp.settle(1341, pg_temp.b('Pair', 1, 205), 'invoice'), 'paid_by.kind'), 'invoice', 'the rest is charged');
select is(pg_temp.f(pg_temp.cancel(5, 1342, 'Pair', 205), 'credit_open') || ' ' || pg_temp.credited(), 'false 2 -9000',
  'the course cancelled in time: both invoices are credited, that of the evening given up before too');
select is((select string_agg(n::text, ' ') from (select count(*) as n from public.invoices c where c.credit_of_invoice_id in
            ((pg_temp.en('Pair', 205)).paid_ref, (select paid_ref from public.session_bookings where id = pg_temp.b('Pair', 2, 205)))
            group by c.credit_of_invoice_id) x), '1 1', 'each of them once');
select is(pg_temp.f(pg_temp.cancel(5, 1343, 'Pair', 205), 'state') || ' ' || pg_temp.credited(), 'cancelled 0 0', 'cancelled again, nothing more is credited');
do $$ begin
  perform pg_temp.run_as(1, format('select public.session_exception_save(%L, %L, %s, %L, %L, %L)::text', t.workspace_id, t.id, t.revision,
    (select recurrence_date from public.sessions where id = pg_temp.s('Pair off', 2)), '{"kind": "cancelled"}', 'cancel'))
    from public.session_timetable_entries t where t.course_series_id = pg_temp.c('Pair off');
end $$;
select is((select state from public.session_bookings where id = pg_temp.b('Pair off', 2, 205)) || ' ' || pg_temp.credited() || ' ' || pg_temp.standing('Pair off', 205),
  'cancelled 0 0 active 7000 EUR open 7000', 'the business calls that evening off: no credit note, and the amount stays');
select is((select count(*) || ' ' || count(*) filter (where facts ? 'paid_kind') from public.session_notices
            where booking_id = pg_temp.b('Pair off', 2, 205) and kind = 'session_called_off'), '1 0', 'and the notice announces no money back');
do $$ begin perform pg_temp.change('Pair off', '{"retired": true}', 'cancel'); end $$;
select is(pg_temp.credited() || ' ' || pg_temp.standing('Pair off', 205), '1 -2000 cancelled 7000 EUR open none business in time let go',
  'the whole course called off: the invoice of the evening is credited once');
do $$ begin
  update public.session_enrolments set cancel_deadline = now() - interval '1 minute' where id = (pg_temp.en('Pair late', 205)).id;
  perform pg_temp.settle(1344, pg_temp.b('Pair late', 1, 205), 'invoice');
end $$;
select is(pg_temp.f(pg_temp.cancel(5, 1345, 'Pair late', 205), 'credit_open') || ' ' || pg_temp.credited() || ' ' || pg_temp.standing('Pair late', 205),
  'false 0 0 cancelled 7000 EUR open none person late kept', 'the course cancelled late with its amount kept: neither invoice is credited');
do $$ begin
  perform pg_temp.give_up(5, 1346, pg_temp.b('Pair by evening', 2, 205)); perform pg_temp.give_up(5, 1347, pg_temp.b('Pair by evening', 1, 205));
end $$;
select is(pg_temp.credited(), '0 0', 'evenings given up one by one credit nothing');
do $$ begin perform pg_temp.give_up(5, 1348, pg_temp.b('Pair by evening', 3, 205)); end $$;
select is(pg_temp.credited() || ' ' || pg_temp.standing('Pair by evening', 205), '1 -2000 cancelled 7000 EUR open none person in time let go',
  'the last one ends the course, and the invoice is credited once');

-- called off by the business
do $$ begin
  perform pg_temp.make(303, '{"title": "Called off", "occurrences": 3}', '20:00');
  perform pg_temp.book(3, 1240, 'Called off', 203); perform pg_temp.book(4, 1241, 'Called off', 204);
  perform pg_temp.settle(1242, pg_temp.b('Called off', 2, 204), 'invoice');
  update public.session_enrolments set cancel_deadline = now() - interval '1 minute' where course_series_id = pg_temp.c('Called off');
  perform pg_temp.run_as(1, format('select public.session_exception_save(%L, %L, %s, %L, %L, %L)::text', t.workspace_id, t.id, t.revision,
    (select recurrence_date from public.sessions where id = pg_temp.s('Called off', 2)), '{"kind": "cancelled"}', 'cancel'))
    from public.session_timetable_entries t where t.course_series_id = pg_temp.c('Called off');
end $$;
select is(pg_temp.held('Called off', 203) || ' ' || pg_temp.standing('Called off', 203), '2 2 active 9000 EUR open 9000',
  'one evening called off: the amount stays');
select set_config('t.credits', pg_temp.invoices(), true);
do $$ begin perform pg_temp.change('Called off', '{"retired": true}', 'cancel'); end $$;
select is(pg_temp.standing('Called off', 203), 'cancelled 9000 EUR open none business in time let go', 'all called off: nothing is owed');
select is(pg_temp.standing('Called off', 204) || ' ' || split_part(pg_temp.invoices(), ' ', 3)::int - split_part(current_setting('t.credits'), ' ', 3)::int,
  'cancelled 9000 EUR open none business in time let go -9000', 'and what was paid is given back');
do $$ begin
  update public.services set session_min_participants = 2 where id = pg_temp.u(303);
  insert into public.session_course_series (id, workspace_id, service_id, title, occurrences) values
    (pg_temp.u(805), pg_temp.u(101), pg_temp.u(303), 'Too few', 1);
  insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity, origin, state) values
    (pg_temp.u(101), pg_temp.u(303), pg_temp.u(502), pg_temp.u(402), pg_temp.u(805), now() + interval '80 minutes', now() + interval '130 minutes', 12, 'single', 'scheduled');
  perform pg_temp.book(3, 1250, 'Too few', 203);
  perform public.session_offers_tick();
  update public.services set session_min_participants = null where id = pg_temp.u(303);
end $$;
select is(pg_temp.standing('Too few', 203), 'cancelled 9000 EUR open none business in time let go', 'called off for too few people, nothing is owed either');

-- ── a course turned back into a class: the sessions beyond the weeks made ahead follow ──
do $$ begin
  perform pg_temp.make(303, '{"title": "Turned", "occurrences": 20}', '21:00');
  perform set_config('t.entry', (select id::text from public.session_timetable_entries where course_series_id = pg_temp.c('Turned')), true);
  perform pg_temp.change('Turned', jsonb_build_object('service_id', pg_temp.u(301), 'course_series_id', null), 'keep');
end $$;
select is((select count(*) || ' ' || count(*) filter (where course_series_id is null and offered_price_minor = 2000) from public.sessions
            where entry_id = current_setting('t.entry')::uuid and state = 'scheduled'), '20 20', 'no evening is left in a course that is none any more');

-- ── an enrolment made before courses had an amount ──
do $$ begin
  perform pg_temp.make(303, '{"title": "Before", "occurrences": 2}', '22:00');
  insert into public.session_enrolments (id, workspace_id, course_series_id, member_id) values
    (pg_temp.u(811), pg_temp.u(101), pg_temp.c('Before'), pg_temp.u(203)), (pg_temp.u(812), pg_temp.u(101), pg_temp.c('Before'), pg_temp.u(204));
  insert into public.session_bookings (workspace_id, session_id, member_id, state, enrolment_id)
  select pg_temp.u(101), pg_temp.s('Before', n), pg_temp.u(203), 'booked', pg_temp.u(811) from generate_series(1, 2) n;
end $$;
select is(pg_temp.standing('Before', 203) || ' ' || (pg_temp.place('Before', 1, 203))::text,
  'active none open none {"paid_by": null, "currency": null, "pass_held": false, "open_minor": null}', 'has no amount and owes nothing');
select is(pg_temp.f(pg_temp.settle(1260, pg_temp.b('Before', 1, 203), 'invoice'), 'x'), 'DKO14 nothing_open', 'and is never charged');
select is(pg_temp.f(pg_temp.book(3, 1261, 'Before', 203), 'x'), 'DKO08 already_booked', 'it holds the course');
select is(pg_temp.f(pg_temp.cancel(3, 1262, 'Before', 203), 'state') || ' ' || pg_temp.standing('Before', 203), 'cancelled cancelled none open none person in time let go',
  'and is cancelled like any other');
select is(pg_temp.f(pg_temp.book(4, 1263, 'Before', 204), 'sessions'), '2', 'one with no place left in it is no booking: the course is booked anew');

-- ── the course as the person reads it ──
select is(pg_temp.course(4, 'Before') - array['course_series_id', 'sessions', 'enrolment'], jsonb_build_object('title', 'Before', 'service_id', pg_temp.u(303),
  'occurrences', 2, 'price_minor', 9000, 'currency', 'EUR', 'vat_percent', 20, 'join_mode', 'direct', 'first_full_at', null, 'deduct_minor', 0),
  'a course with its price and its VAT');
select is(pg_temp.course(4, 'Before') -> 'sessions' -> 1, (select jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'places_left', 11)
            from public.sessions s where s.id = pg_temp.s('Before', 2)), 'each evening to come with its places');
select is(pg_temp.course(4, 'Before') -> 'enrolment', (select jsonb_build_object('id', e.id, 'state', 'active', 'price_minor', 9000, 'currency', 'EUR',
            'open_minor', 9000, 'paid_by', null, 'cancel_deadline', e.cancel_deadline) from public.session_enrolments e where e.id = (pg_temp.en('Before', 204)).id),
  'and what the person holds');
select is(pg_temp.course(5, 'Before') -> 'enrolment', 'null'::jsonb, 'nothing of another person');
select is(pg_temp.course(1, 'Before', 204) #>> '{enrolment,open_minor}', '9000', 'the desk reads it for a person');
select is(pg_temp.f(pg_temp.courses(3, 204), 'x'), 'DKO08 not_allowed', 'a member does not');
select is(pg_temp.f(pg_temp.courses(6, 204), 'x') || ' ' || pg_temp.courses(6), 'DKO08 not_allowed []', 'and another business reads nothing');
do $$ begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(3), 'role', 'authenticated', 'client_id', 'some-client',
    'amr', jsonb_build_array(jsonb_build_object('method', 'oauth')))::text, true);
  perform set_config('t.assistant', public.session_courses_v1(pg_temp.u(101))::text, true);
  perform set_config('request.jwt.claims', '', true);
end $$;
select is(current_setting('t.assistant'), '[]', 'nor does an assistant');
do $$ begin update public.workspaces set feature_flags = feature_flags || '{"sessions": false}' where id = pg_temp.u(101); end $$;
select is(pg_temp.book(3, 1300, 'Before', 203) || ' ' || pg_temp.cancel(4, 1301, 'Before', 204) || ' ' || pg_temp.courses(4), 'ERR DKN01 ERR DKN01 []',
  'with the sessions off there is no course');

select * from finish();
rollback;
