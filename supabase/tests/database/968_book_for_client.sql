-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The desk books a client into a coming class: known or new, once per request and once per class, onto the waiting list
-- when the class is full, open when nothing pays, and paid by the pass that was named beforehand. The desk's own clients
-- are listed before their first booking, a visit counts at the check-in, a check-in too early says when it opens, and
-- the desk reads the name of a teacher who did not agree to be shown. Rolled back.
begin;
select plan(45);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009592' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as person [n]: its answer, or the refusal's code with its reason (or its detail)
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || (case when d like '{%' then d::jsonb ->> 'reason' else nullif(d, '') end), '');
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end $f$;
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.') else p end
$f$;
-- a person walks in: a member of the business, or somebody new by name
create function pg_temp.walk(n int, p_req int, p_session int, p_member int, p_name text default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_walk_in_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member),
    case when p_name is not null then jsonb_build_object('first_name', p_name) end))
$f$;
-- person [n] books member [p_member], or a new client by name, into class [p_session] without checking in
create function pg_temp.desk(n int, p_req int, p_session int, p_member int, p_name text default null) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_book_for_client_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.u(p_member),
    case when p_name is not null then jsonb_build_object('first_name', p_name) end))
$f$;
-- what person [n] is told before adding [p_member] to class [p_session]
create function pg_temp.before(n int, p_session int, p_member int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_client_place_v1(%L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(p_session), pg_temp.u(p_member)))
$f$;
create function pg_temp.read(n int, p_function text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.%I(%L)::text', p_function, pg_temp.u(101)))
$f$;
-- the names of the teachers as person [n] reads them, a star behind who did not agree
create function pg_temp.teachers(n int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select string_agg(t.name || case when t.agreed then '''' else ''*'' end, '','' order by t.name)
    from public.session_teachers_v1(%L) t', pg_temp.u(101)))
$f$;
create function pg_temp.live(p_session int) returns int language sql stable as $f$
  select count(*)::int from public.session_bookings where session_id = pg_temp.u(p_session) and state <> 'cancelled'
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille with two passes; 3 Nora with nothing; 4 the reception (roster, check-in, bookings); 5 Paul, a
-- member; 6 the owner of another business
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'bookclient9682-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Book Client', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "services": true, "sessions": true, "sessionPasses": true}',
   '{"member": ["makeReservations"], "admin": ["viewRoster", "checkInSessions", "manageReservations"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
-- no approval policy: an invoice is issued and voided at once
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 4, 6), 'active',
       '2026-01-01' from generate_series(1, 6) n;
update public.profiles set display_name = 'Person ' || right(id::text, 1), street = '1 rue X', postal_code = '75001',
       city = 'Paris', country_code = 'FR' where id in (select pg_temp.u(n) from generate_series(1, 5) n);
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin yoga', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Studio 1', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Studio 2', 'yoga', 12),
  (pg_temp.u(403), pg_temp.u(101), 'Studio 3', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben'), (pg_temp.u(503), pg_temp.u(101), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 302) s;
update public.session_practitioners set public_consent = (id <> pg_temp.u(502)) where workspace_id = pg_temp.u(101);
-- 701 next week at 18.00; 702 next week with one place; 703 an appointment; 704 in ten minutes, its check-in open;
-- 705 next week without a price
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at, capacity, origin, state,
                             offered_price_minor, currency)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(v.svc), pg_temp.u(500 + v.who), pg_temp.u(400 + v.who),
       date_trunc('minute', now()) + v.at, date_trunc('minute', now()) + v.at + interval '1 hour', v.cap,
       case when v.svc = 302 then 'appointment' else 'single' end, 'scheduled', v.price, case when v.price is not null then 'EUR' end
  from (values (701, 301, 1, interval '7 days', 1800, 12), (702, 301, 2, interval '8 days', 1800, 1),
               (703, 302, 3, interval '7 days', 6000, 1), (704, 301, 1, interval '10 minutes', 1800, 12),
               (705, 301, 1, interval '9 days', null, 12)) v(id, svc, who, at, price, cap);
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Pass', 10, 180, '{}', 12000, 'EUR');
-- the pass that ends first is taken first, though it is the younger one
insert into public.session_entitlements (id, workspace_id, member_id, product_id, product, sessions_left, valid_from, valid_until,
                                         state, source_kind, granted_by_member_id, grant_reason, created_datetime)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(202), pg_temp.u(901),
       jsonb_build_object('kind', 'session_pass', 'name', v.name, 'sessions', 10, 'category_ids', '[]'::jsonb), v.n,
       public.workspace_today(pg_temp.u(101)) - 10, public.workspace_today(pg_temp.u(101)) + v.days, 'active', 'grant',
       pg_temp.u(201), 'welcome', now() - v.age
  from (values (911, 'Late pass', 10, 90, interval '5 days'), (912, 'Pass', 9, 30, interval '1 day')) v(id, name, n, days, age);

-- ── a new client, on the phone ──
do $$ begin
  perform set_config('t.before', pg_temp.before(4, 701, null), true);
  perform set_config('t.noe', pg_temp.desk(4, 1001, 701, null, 'Noe'), true);
end $$;
select is(pg_temp.f(current_setting('t.before'), 'check_in_open'), 'false', 'the check-in of next week''s class is not open');
select is(pg_temp.f(current_setting('t.before'), 'price_minor') || ' ' || pg_temp.f(current_setting('t.before'), 'vat_percent')::numeric::int,
  '1800 20', 'the open price is told with its VAT');
select ok(current_setting('t.before')::jsonb -> 'pays_with' = 'null'::jsonb, 'nothing pays for somebody new');
select is(pg_temp.f(current_setting('t.noe'), 'state'), 'booked', 'Noe is booked into the class of next week');
select ok((select checked_in_at is null and paid_ref is null from public.session_bookings
            where id = pg_temp.f(current_setting('t.noe'), 'booking_id')::uuid), 'he is not checked in, and nothing paid');
select ok((select user_id is null and origin = 'guest' from public.members
            where id = pg_temp.f(current_setting('t.noe'), 'member_id')::uuid), 'he has no account');
select is(public.session_place_open_minor(pg_temp.f(current_setting('t.noe'), 'booking_id')::uuid)::int, 1800,
  'his place is open with the price of the class');
select is(pg_temp.f(pg_temp.desk(4, 1001, 701, null, 'Noe'), 'booking_id'), pg_temp.f(current_setting('t.noe'), 'booking_id'),
  'the same request answers the first booking');
select is(pg_temp.live(701), 1, 'and books nobody twice');
select is((select count(*)::int from public.members where workspace_id = pg_temp.u(101) and managed_name = 'Noe'), 1,
  'nor makes a second client');
select is(pg_temp.desk(4, 1001, 701, null, 'Lea'), 'ERR DKO10', 'the same request with another name is refused');

-- ── a known client with a pass ──
select is(pg_temp.f(pg_temp.before(4, 701, 202), 'pays_with.entitlement_id'), pg_temp.u(912)::text, 'the pass that ends first is named');
select is(pg_temp.f(pg_temp.before(4, 701, 202), 'pays_with.name') || ' ' || pg_temp.f(pg_temp.before(4, 701, 202), 'pays_with.sessions_left'),
  'Pass 9', 'with its name and the sessions left');
select is(pg_temp.f(pg_temp.desk(4, 1002, 701, 202), 'already'), 'false', 'Camille is booked');
select is((select u.entitlement_id from public.session_entitlement_uses u join public.session_bookings b on b.id = u.booking_id
            where b.session_id = pg_temp.u(701) and b.member_id = pg_temp.u(202)), pg_temp.u(912), 'the pass named before is the one that paid');
select is(pg_temp.f(pg_temp.before(4, 701, 202), 'booked_state'), 'booked', 'the class is told as booked for her');
select is(pg_temp.f(pg_temp.desk(4, 1003, 701, 202), 'already'), 'true', 'a second booking says that she is booked');
select is(pg_temp.live(701), 2, 'and she keeps her one place');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(912)), 8, 'paid once');

-- ── a full class ──
do $$ begin perform pg_temp.desk(4, 1004, 702, 203); end $$;
select is(pg_temp.f(pg_temp.before(4, 702, 202), 'full') || ' ' || pg_temp.f(pg_temp.before(4, 702, 202), 'waiting_list'), 'true true',
  'the full class and its waiting list are told before');
select is(pg_temp.f(pg_temp.desk(4, 1005, 702, 202), 'state'), 'waiting', 'she is put on the waiting list');
select is((select sessions_left from public.session_entitlements where id = pg_temp.u(912)), 8, 'waiting takes nothing');
select is(pg_temp.f(pg_temp.desk(4, 1006, 702, 202), 'already'), 'true', 'nobody waits twice');

-- ── who may, and for what ──
select is(pg_temp.desk(5, 1007, 701, 203), 'ERR DKN01', 'a member without the right books nobody');
select is(pg_temp.before(5, 701, 202), 'ERR DKN01', 'and is not told what a client holds');
select is(pg_temp.desk(6, 1008, 701, 203), 'ERR DKN01', 'nor is the owner of another business');
select is(pg_temp.desk(4, 1009, 703, 203), 'ERR DKO14 unknown', 'an appointment is no class');
select is(pg_temp.f(pg_temp.before(4, 705, 202), 'price_minor'), null, 'a class without a price says nothing about paying');

-- ── what can be booked ──
do $$ begin perform set_config('t.opts', pg_temp.read(4, 'session_book_for_client_options_v2'), true); end $$;
select is(current_setting('t.opts')::jsonb #>> '{classes,0,name}', 'Yin yoga', 'the classes are offered');
select is(jsonb_array_length(current_setting('t.opts')::jsonb #> '{classes,0,dates}'), 4, 'with their coming dates, no appointment among them');
select is(current_setting('t.opts')::jsonb -> 'appointments', '[]'::jsonb, 'with the appointments off none is offered');
select is(pg_temp.read(6, 'session_book_for_client_options_v2'), 'ERR DKN01', 'another business is told nothing');

-- ── the check-in ──
select is(pg_temp.f(pg_temp.before(4, 704, 203), 'check_in_open'), 'true', 'ten minutes before, the check-in is open');
select is(pg_temp.f(pg_temp.walk(4, 1010, 704, 203), 'state'), 'attended', 'the walk-in books and checks in');
select ok((select (c ->> 'last_visit')::timestamptz > now() from jsonb_array_elements(
    pg_temp.read(4, 'session_desk_customers_v1')::jsonb -> 'customers') c where c ->> 'member_id' = pg_temp.u(203)::text),
  'her visit counts before the class starts');
do $$
declare d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(4), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  begin
    perform public.session_check_in_core(pg_temp.u(101), pg_temp.u(1011), pg_temp.f(current_setting('t.noe'), 'booking_id')::uuid, 'roster');
  exception when others then get stacked diagnostics d = pg_exception_detail;
  end;
  perform set_config('request.jwt.claims', '', true);
  perform set_config('t.early', d, true);
end $$;
select is(current_setting('t.early')::jsonb ->> 'reason', 'too_early', 'next week''s class is too early to check in');
select is((current_setting('t.early')::jsonb ->> 'opens_at')::timestamptz,
  (pg_temp.f(current_setting('t.before'), 'check_in_opens_at'))::timestamptz, 'and the refusal says when it opens');

-- ── the clients and the teachers of the desk ──
do $$
declare v uuid;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(4), 'role', 'authenticated')::text, true);
  v := public.session_client_create(pg_temp.u(101), '{"first_name": "Zoe"}');
  perform set_config('request.jwt.claims', '', true);
end $$;
select ok(pg_temp.read(4, 'session_desk_customers_v1')::jsonb -> 'customers' @> '[{"name": "Zoe", "last_visit": null}]',
  'a client made at the desk is listed before any booking');
select is(pg_temp.teachers(4), 'Ana,Ben*,Cleo', 'the desk reads every teacher and who did not agree to be shown');
select is(pg_temp.teachers(5), 'Ana,Cleo', 'a member reads only those who agreed');

-- ── who leads a class (1337): Ana leads the last one, Ben teaches it too, Cleo organises it ──
insert into public.session_leaders (workspace_id, session_id, practitioner_id, role, position)
select pg_temp.u(101), pg_temp.u(705), pg_temp.u(l.who), l.role, l.place
  from (values (502, 'teacher', 1), (503, 'organiser', 2)) l(who, role, place);
-- the class s among what person n may book a client into
create function pg_temp.offered(n int, s int) returns jsonb language sql as $f$
  select d from jsonb_array_elements(pg_temp.read(n, 'session_book_for_client_options_v2')::jsonb #> '{classes,0,dates}') d
   where d ->> 'session_id' = pg_temp.u(s)::text;
$f$;
select is(pg_temp.offered(4, 705) -> 'leaders', public.session_leaders_json(pg_temp.u(705)),
          'the desk reads every leader of a class it books into');
select is((select string_agg((l ->> 'name') || ' ' || (l ->> 'role'), ', ' order by o)
             from jsonb_array_elements(pg_temp.offered(4, 705) -> 'leaders') with ordinality t(l, o)),
          'Ana teacher, Ben teacher, Cleo organiser', 'the lead first, then the others in their order, with their roles');
select is(pg_temp.offered(4, 705) ->> 'practitioner', 'Ana', 'and the lead alone beside them, as before');
select is(jsonb_array_length(pg_temp.offered(4, 704) -> 'leaders'), 1, 'a class with one leader names that one');
-- the booking page reads the leaders beside the classes and their names from session_teachers_v1
select is(pg_temp.run_as(5, format('select string_agg(t.name, '','' order by l.position) from public.session_leaders l
            join public.session_teachers_v1(%L) t on t.practitioner_id = l.practitioner_id where l.session_id = %L',
            pg_temp.u(101), pg_temp.u(705))), 'Ana,Cleo', 'on the booking page a member is named only the leaders who agreed');

select * from finish();
rollback;
