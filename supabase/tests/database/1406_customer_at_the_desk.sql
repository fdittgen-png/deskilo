-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The desk finds everybody the business has on record: a customer added for an invoice, and a guest who bought a pass
-- online. They are booked, checked in, moved, cancelled, sold to and listed on the one record they have, under the name of
-- their billing record. A record that is archived, met once only, names no person, is paused, has left or belongs to
-- another business is neither found nor booked, without a reason. A teacher finds their own clients only. Nothing opens for
-- the customer: no login, no right, no place in the directory, no desk. Rolled back.
begin;
select plan(47);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00014060' || lpad(n::text, 4, '0'))::uuid;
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
-- the records of the test by name: customers are numbered by the server, so their ids are kept here
create temp table who (key text primary key, id uuid not null);
create function pg_temp.m(p_key text) returns uuid language sql stable as $f$ select id from who where key = p_key $f$;
-- the owner adds a customer for an invoice
create function pg_temp.customer(p_key text, p_party jsonb, p_owner int default 1, p_workspace int default 101) returns void
language sql as $f$
  insert into who select p_key, pg_temp.run_as(p_owner, format('select public.billing_customer_create_v1(%L, %L::jsonb)::text',
                                                              pg_temp.u(p_workspace), p_party))::uuid
$f$;
-- the names person [n] finds for [p_query], in their order; and the whole answer
create function pg_temp.search(n int, p_query text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_clients_v1(%L, %L)::text', pg_temp.u(101), p_query))
$f$;
create function pg_temp.finds(n int, p_query text) returns text language sql as $f$
  select case when a like 'ERR%' then a
              else coalesce((select string_agg(c ->> 'name', ', ' order by i)
                               from jsonb_array_elements(a::jsonb) with ordinality x (c, i)), 'nobody') end
    from (select pg_temp.search(n, p_query) as a) s
$f$;
-- person [n] books the record [p_key] into class [p_session], or lets them walk in
create function pg_temp.book(n int, p_req int, p_session int, p_key text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_book_for_client_v1(%L, %L, %L, %L)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.m(p_key)))
$f$;
create function pg_temp.walk(n int, p_req int, p_session int, p_key text) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_walk_in_v1(%L, %L, %L, %L, null)::text', pg_temp.u(101),
    pg_temp.u(p_req), pg_temp.u(p_session), pg_temp.m(p_key)))
$f$;
-- person [n] calls the desk function [p_function] with a request and one more id
create function pg_temp.act(n int, p_function text, p_req int, p_id uuid, p_more text default '') returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.%I(%L, %L, %L%s)::text', p_function, pg_temp.u(101), pg_temp.u(p_req), p_id, p_more))
$f$;
-- the booking of [p_key] in class [p_session], as it is at this moment of a statement
create function pg_temp.b(p_key text, p_session int) returns public.session_bookings language sql volatile as $f$
  select b from public.session_bookings b where b.session_id = pg_temp.u(p_session) and b.member_id = pg_temp.m(p_key)
   order by b.created_datetime desc limit 1
$f$;
-- the persons of a class as person [n] reads its roster
create function pg_temp.roster(n int, p_session int) returns text language sql as $f$
  select string_agg(p ->> 'person', ', ' order by i)
    from jsonb_array_elements(pg_temp.run_as(n, format('select public.session_roster_v1(%L, %L)::text', pg_temp.u(101),
                                                       pg_temp.u(p_session)))::jsonb -> 'places') with ordinality x (p, i)
$f$;
-- the names of the customers page as person [n] reads it, one without an account with a star
create function pg_temp.page(n int) returns text language sql as $f$
  select coalesce(string_agg((c ->> 'name') || case when (c ->> 'has_account')::boolean then '' else '*' end, ', ' order by i), 'nobody')
    from jsonb_array_elements(pg_temp.run_as(n, format('select public.session_desk_customers_v1(%L)::text',
                                                       pg_temp.u(101)))::jsonb -> 'customers') with ordinality x (c, i)
$f$;
grant execute on all functions in schema pg_temp to authenticated;

-- 1 the owner; 2 Camille, a member; 3 Ana, a teacher who reads rosters; 4 the reception (roster, check-in, bookings);
-- 5 Dirk, who checks people in and reads the directory, but books for nobody; 6 the owner of another business; 7 Gaston, who
-- is no member and buys a pass online; 8 Paul, a member without any of these rights
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'desk1406-' || n || '@example.test',
       '', now(), now(), now() from generate_series(1, 8) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address, default_locale) values
  (pg_temp.u(101), 'Studio Every Customer', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"invoicing": true, "standaloneInvoicing": true, "invoiceCreditNotes": true, "onlinePayments": true, "services": true,
     "sessions": true, "sessionPasses": true, "sessionAppointments": true, "customRoles": true,
     "workspaceOverview": true, "billingCustomers": true}',
   '{"member": ["makeReservations"], "admin": ["viewRoster", "checkInSessions", "manageReservations"]}',
   'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
   '4 avenue de Castelnau, 34120 Pézenas', 'fr'),
  (pg_temp.u(102), 'Another studio', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(6), '{"services": true, "sessions": true, "invoicing": true, "billingCustomers": true}',
   '{}', 'vat_registered', '', '', '', '', '', '', 'fr');
-- its first invoice waits for no answer about VAT, and no approval policy: an invoice is issued at once
update public.workspaces set vat_regime_confirmed_at = now() where id = pg_temp.u(101);
delete from public.validation_policies where workspace_id = pg_temp.u(101);
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
select pg_temp.u(200 + n), pg_temp.u(case when n = 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 4, 6), 'active',
       '2026-01-01' from generate_series(1, 8) n where n <> 7;
update public.profiles set display_name = 'Person ' || right(id::text, 1) where id in (select pg_temp.u(n) from generate_series(1, 8) n);
do $$
declare r uuid;
begin
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'practitioner', array['viewRoster', 'checkInSessions', 'bookOwnAppointments']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(203));
  insert into public.workspace_roles (workspace_id, key, permissions)
  values (pg_temp.u(101), 'greeter', array['checkInSessions', 'viewDirectory']) returning id into r;
  insert into public.workspace_role_members (workspace_id, role_id, member_id) values (pg_temp.u(101), r, pg_temp.u(205));
end $$;
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from) values
  (pg_temp.u(601), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01') on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, vat_rate_id, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yin yoga', 2000, pg_temp.u(601), 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Massage', 6000, pg_temp.u(601), 60, 'appointment', 1, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity)
select pg_temp.u(400 + n), pg_temp.u(101), 'Studio ' || n, 'yoga', 12 from generate_series(1, 4) n;
insert into public.session_practitioners (id, workspace_id, display_name, member_id, public_consent) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana', pg_temp.u(203), true), (pg_temp.u(502), pg_temp.u(101), 'Ben', null, true),
  (pg_temp.u(503), pg_temp.u(101), 'Cleo', pg_temp.u(202), true);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(501, 503) p, generate_series(301, 302) s;
insert into public.session_practitioner_hours (workspace_id, practitioner_id, weekday, on_date, starts, ends, available)
select pg_temp.u(101), pg_temp.u(501), d, null, '09:00', '12:00', true from generate_series(1, 7) d;
insert into public.session_course_series (id, workspace_id, service_id, title, occurrences)
values (pg_temp.u(801), pg_temp.u(101), pg_temp.u(301), 'Yoga for beginners', 2);
-- 701 Ben's class next week; 702 the week after; 703 Ana's class in ten minutes, its check-in open; 704 one place, taken by
-- Camille; 705 and 706 a course; 707 the class of Camille Gaston buys, 708 his next one; 709 a class that asks before a place is given
insert into public.sessions (id, workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at, ends_at, capacity,
                             origin, state, offered_price_minor, currency)
select pg_temp.u(v.id), pg_temp.u(101), pg_temp.u(301), pg_temp.u(v.who), pg_temp.u(v.room), pg_temp.u(v.course),
       date_trunc('minute', now()) + v.at, date_trunc('minute', now()) + v.at + interval '1 hour', v.cap, 'single', 'scheduled',
       v.price, case when v.price is not null then 'EUR' end
  from (values (701, 502, 401, null, interval '7 days', 12, null), (702, 502, 401, null, interval '14 days', 12, null),
               (703, 501, 402, null, interval '10 minutes', 12, null), (704, 502, 401, null, interval '9 days', 1, null),
               (705, 502, 401, 801, interval '10 days', 12, null), (706, 502, 401, 801, interval '11 days', 12, null),
               (707, 503, 403, null, interval '15 minutes', 12, 1800), (708, 503, 403, null, interval '6 days', 12, 1800),
               (709, 502, 404, null, interval '5 days', 12, null)) v(id, who, room, course, at, cap, price);
insert into public.class_public_workspaces (workspace_id) values (pg_temp.u(101));
insert into public.class_teacher_opt_ins (workspace_id, practitioner_id, member_id, account_id)
values (pg_temp.u(101), pg_temp.u(503), pg_temp.u(202), pg_temp.u(2));
insert into public.class_listings (session_id, workspace_id, service_id, practitioner_id, audience)
select s.id, s.workspace_id, s.service_id, s.practitioner_id, 'registered' from public.sessions s
 where s.id in (pg_temp.u(707), pg_temp.u(708));
insert into public.session_entitlement_products (id, workspace_id, kind, name, sessions, validity_days, category_ids, price_minor,
                                                 currency, catalogue_item_id)
values (pg_temp.u(901), pg_temp.u(101), 'session_pass', 'Three classes', 3, 180, '{}', 6000, 'EUR', null);
insert into public.setting_values (scope, workspace_id, key, value, note)
values ('workspace', pg_temp.u(101), 'sessions.guest_purchases', 'true'::jsonb, 'the studio sells to guests');

insert into who values ('camille', pg_temp.u(202));
-- the customers of the invoices, all of one family name, so that one search looks for all of them
do $$ begin
  perform pg_temp.customer('nadia', '{"first_name": "Nadia", "last_name": "Rocher"}');
  perform pg_temp.customer('rita', '{"first_name": "Rita", "last_name": "Rocher", "company": "Rocher Conseil"}');
  perform pg_temp.customer('archived', '{"first_name": "Alix", "last_name": "Rocher"}');
  perform pg_temp.customer('once', '{"first_name": "Odile", "last_name": "Rocher"}');
  perform pg_temp.customer('company', '{"company": "Rocher SARL"}');
  perform pg_temp.customer('elsewhere', '{"first_name": "Elsa", "last_name": "Rocher"}', 6, 102);
end $$;
update public.members set one_time = true where id = pg_temp.m('once');
do $$ begin
  perform pg_temp.run_as(1, format('select public.billing_customer_archive_v1(%L, %L, true, 1)::text', pg_temp.u(101), pg_temp.m('archived')));
end $$;
-- beside them a client made at the desk, one who is paused and one who has left
with made as (
  insert into public.members (workspace_id, user_id, status, origin, managed_by, managed_name, joined_at)
  select pg_temp.u(101), null, v.status, 'guest', pg_temp.u(1), v.name, '2026-01-01'
    from (values ('active', 'Mona Rocher'), ('paused', 'Pia Rocher'), ('exited', 'Xenia Rocher')) v(status, name)
  returning id, managed_name)
insert into who select case managed_name when 'Mona Rocher' then 'mona' when 'Pia Rocher' then 'paused' else 'left' end, id from made;

-- ── the whole way in one line ──
do $$ begin
  perform set_config('t.page_before', pg_temp.page(1), true);
  perform set_config('t.found', pg_temp.finds(4, 'nadia ro'), true);
  perform set_config('t.booked', pg_temp.book(4, 1001, 701, 'nadia'), true);
end $$;
select is(format('%s | %s | %s', current_setting('t.found'),
                 pg_temp.f(current_setting('t.booked'), 'state') || ' ' || pg_temp.f(current_setting('t.booked'), 'person'),
                 (select count(*) from public.members m left join public.billing_parties b on b.member_id = m.id
                   where m.workspace_id = pg_temp.u(101) and concat(m.managed_name, b.first_name, b.last_name) ilike '%nadia%')),
          'Nadia Rocher | booked Nadia Rocher | 1',
          'a customer added for an invoice is found at the desk and booked into a class, and there is still one record');
select is(current_setting('t.page_before') || ' | ' || pg_temp.page(1), 'Mona Rocher* | Mona Rocher*, Nadia Rocher*',
          'the customers page lists her from her first booking on, without an account; who was only invoiced stays off it');

-- ── who is found ──
select is(pg_temp.finds(4, 'rocher'), 'Mona Rocher, Nadia Rocher, Rita Rocher',
          'the desk finds the client it made and both customers, by the person''s name: not the archived one, the one met once, the company, the paused one or the one who left');
select is(pg_temp.finds(4, 'conseil'), 'nobody', 'nor is a person found by the company they are invoiced as');
select is(pg_temp.finds(5, 'rocher') || ' | ' || pg_temp.finds(5, 'person 2'), 'Mona Rocher | Person 2',
          'whoever reads the directory and books for nobody finds the active members as before, and none of the customers');
select is((select string_agg(distinct k, ',' order by k) from jsonb_array_elements(pg_temp.search(5, 'rocher')::jsonb) c, jsonb_object_keys(c) k),
          'last_with_me,member_id,name', 'and reads a name, nothing more');
select is(pg_temp.book(5, 1002, 701, 'rita'), 'ERR DKN01', 'finding them books nothing: Dirk may not');
select is(pg_temp.finds(8, 'rocher'), 'ERR DKN01', 'a member without the right searches nobody');
select is(pg_temp.finds(6, 'rocher'), 'ERR DKN01', 'nor does the owner of another business');

-- ── who is not booked, and Rita beside them who is ──
select is(pg_temp.book(4, 1011, 701, 'archived'), 'ERR DKO08 not_allowed', 'an archived customer is not booked');
select is(pg_temp.book(4, 1012, 701, 'once'), 'ERR DKO08 not_allowed', 'nor one met once only');
select is(pg_temp.book(4, 1013, 701, 'company'), 'ERR DKO08 not_allowed', 'nor a company without a person');
select is(pg_temp.book(4, 1014, 701, 'paused'), 'ERR DKO08 not_allowed', 'nor a paused member');
select is(pg_temp.book(4, 1015, 701, 'left'), 'ERR DKO08 not_allowed', 'nor one who left');
select is(pg_temp.book(4, 1016, 701, 'elsewhere'), 'ERR DKO08 not_allowed', 'nor the customer of another business');
select is(pg_temp.f(pg_temp.book(4, 1017, 701, 'rita'), 'person'), 'Rita Rocher', 'the customer with a company is, as the person she is');

-- ── from the roster to the fee ──
select is(pg_temp.roster(4, 701), 'Nadia Rocher, Rita Rocher', 'the roster names both by the same name');
do $$ begin
  perform set_config('t.walk', pg_temp.walk(4, 1021, 703, 'nadia'), true);
end $$;
select is(pg_temp.f(current_setting('t.walk'), 'state') || ' ' || pg_temp.f(current_setting('t.walk'), 'person'), 'attended Nadia Rocher',
          'she walks into the class that is about to start and is checked in');
select is(pg_temp.f(pg_temp.act(4, 'session_move_booking_v1', 1022, (pg_temp.b('nadia', 701)).id, format(', %L', pg_temp.u(702))), 'state'),
          'booked', 'the desk moves her place to the week after');
select is(pg_temp.act(4, 'cancel_session_booking', 1023, (pg_temp.b('rita', 701)).id) !~ '^ERR' and (pg_temp.b('rita', 701)).state = 'cancelled', true,
          'and cancels Rita''s for her');
select is(pg_temp.act(4, 'session_cancel_for_business_v1', 1024, (pg_temp.b('nadia', 702)).id, ', 0') !~ '^ERR'
          and (pg_temp.b('nadia', 702)).state = 'cancelled' and (pg_temp.b('nadia', 702)).cancelled_side = 'business', true,
          'the business takes back its own class for Nadia');
do $$ begin
  perform pg_temp.book(4, 1025, 704, 'camille');
end $$;
select is(pg_temp.f(pg_temp.book(4, 1026, 704, 'nadia'), 'state') || ' ' || pg_temp.f(pg_temp.act(4, 'cancel_session_booking', 1027, (pg_temp.b('camille', 704)).id), 'state')
          || ' ' || (pg_temp.b('nadia', 704)).state, 'waiting cancelled booked', 'she waits for a full class and gets the place that becomes free');
select is(pg_temp.f(pg_temp.act(4, 'session_course_book_v1', 1028, pg_temp.u(801), format(', %L', pg_temp.m('nadia'))), 'sessions'), '2',
          'she is booked into a whole course');
select is(pg_temp.f(pg_temp.act(4, 'book_session_once', 1029, pg_temp.u(709), format(', %L', pg_temp.m('archived'))), 'reason'), 'ERR DKO08 not_allowed',
          'each of these asks the same question: the archived customer is refused here too');
do $$ begin
  perform set_config('t.sold', pg_temp.act(1, 'session_entitlement_sell_v1', 1031, pg_temp.m('nadia'),
                                           format(', %L, ''credit'', ''pays on Friday''', pg_temp.u(901))), true);
end $$;
select is((select format('%s %s', i.member_name, i.total_cents) from public.invoices i
            where i.id = pg_temp.f(current_setting('t.sold'), 'invoice_id')::uuid), 'Nadia ROCHER 6000',
          'the desk sells her a pass, and the invoice names her billing record');
select is(pg_temp.f(pg_temp.run_as(4, format('select public.session_client_place_v1(%L, %L, %L)::text', pg_temp.u(101), pg_temp.u(708),
                                             pg_temp.m('nadia'))), 'pays_with.name'), 'Three classes', 'the pass pays for her next class');
do $$ begin
  perform pg_temp.book(4, 1032, 708, 'nadia');
end $$;
select is((select e.sessions_left from public.session_entitlements e where e.member_id = pg_temp.m('nadia')), 2, 'and is used by it');
select is((select string_agg(p ->> 'name', ', ') from jsonb_array_elements(
             pg_temp.run_as(1, format('select public.passes_ending_v1(%L)::text', pg_temp.u(101)))::jsonb -> 'passes') p), 'Nadia Rocher',
          'a pass that is nearly used up is on the list of whoever manages the classes, with her name');
select is((select count(*)::int from public.session_notices n where n.member_id = pg_temp.m('nadia')
            and public.session_notice_drop_reason(n) is distinct from 'no_recipient'), 0, 'no notice looks for an account she does not have');

-- ── a class that asks first ──
update public.workspaces set feature_flags = feature_flags || '{"sessionRequests": true}' where id = pg_temp.u(101);
update public.sessions set join_mode = 'request' where id = pg_temp.u(709);
do $$ begin
  perform set_config('t.asked', pg_temp.run_as(4, format('select public.session_join_request_send_v1(%L, %L, %L, null, %L)::text',
    pg_temp.u(101), pg_temp.u(1036), pg_temp.u(709), pg_temp.m('nadia'))), true);
end $$;
select is((select string_agg((r ->> 'person') || ' ' || (r ->> 'state'), ', ') from jsonb_array_elements(
             pg_temp.run_as(1, format('select public.session_join_requests_v1(%L)::text', pg_temp.u(101)))::jsonb) r), 'Nadia Rocher requested',
          'a request sent for her names her to whoever decides it');
update public.workspaces set feature_flags = feature_flags - 'sessionRequests' where id = pg_temp.u(101);

-- ── the late check-in ──
update public.sessions set starts_at = now() - interval '5 hours', ends_at = now() - interval '4 hours', state = 'completed'
 where id = pg_temp.u(709);
insert into public.session_bookings (workspace_id, session_id, member_id, state) values (pg_temp.u(101), pg_temp.u(709), pg_temp.m('rita'), 'no_show');
select is(pg_temp.f(pg_temp.act(4, 'session_late_check_in_v1', 1041, (pg_temp.b('rita', 709)).id), 'pending'), 'true',
          'the reception asks to have Rita counted as come after the class was closed');

-- ── the teacher ──
select is(pg_temp.finds(3, 'rocher') || ' | ' || pg_temp.page(3), 'Nadia Rocher | Nadia Rocher*',
          'Ana finds and lists Nadia, who came to her class, and nobody else');
select is(pg_temp.walk(3, 1051, 703, 'rita'), 'ERR DKO08 not_allowed', 'Rita, who never came to her, she does not let in');
do $$ begin
  perform set_config('t.massage', pg_temp.run_as(3, format('select public.appointment_book_for_client_v1(%L, %L, %L, %L, %L, %L)::text',
    pg_temp.u(101), pg_temp.u(1052), pg_temp.u(302), pg_temp.u(501),
    (((now() at time zone 'Europe/Paris')::date + 3) + time '09:00') at time zone 'Europe/Paris', pg_temp.m('nadia'))), true);
end $$;
select is(pg_temp.f(current_setting('t.massage'), 'state') || ' ' || pg_temp.f(current_setting('t.massage'), 'client'), 'booked Nadia Rocher',
          'Nadia she books an appointment with herself');

-- Ana is away on the day of the massage
update public.workspaces set feature_flags = feature_flags || '{"memberAbsences": true}' where id = pg_temp.u(101);
insert into public.member_absences (id, workspace_id, member_id, kind, starts_at, ends_at, first_day, last_day, state)
select pg_temp.u(1055), pg_temp.u(101), pg_temp.u(203), 'leave', d::timestamp at time zone 'Europe/Paris',
       (d + 1)::timestamp at time zone 'Europe/Paris', d, d, 'approved' from (select (now() at time zone 'Europe/Paris')::date + 3 as d) x;
select is(pg_temp.f(pg_temp.run_as(1, format('select public.absence_sessions_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(1055))),
                    'sessions.0.people.0.person'), 'Nadia Rocher', 'what her absence touches names Nadia, who is to be told');

-- ── a guest who bought a pass online, where the business also takes requests for a class ──
update public.workspaces set feature_flags = feature_flags || '{"sessionRequests": true}' where id = pg_temp.u(101);
do $$ begin
  perform set_config('t.bought', pg_temp.run_as(7, format('select public.class_buy_v1(%L, %L, %L, %L, %L::jsonb)::text', pg_temp.u(101),
    pg_temp.u(1061), pg_temp.u(707), pg_temp.u(901),
    '{"first_name": "Gaston", "last_name": "Roux", "street": "2 rue Y", "postal_code": "69001", "city": "Lyon", "country_code": "FR"}')), true);
  insert into who select 'gaston', g.member_id from public.class_guest_keys g where g.account_id = pg_temp.u(7);
  insert into public.invoice_matches (workspace_id, invoice_id, paid_cents, resolution, status)
  select pg_temp.u(101), i.id, 6000, 'exact', 'confirmed' from public.invoices i where i.member_id = pg_temp.m('gaston');
end $$;
select is(pg_temp.f(current_setting('t.bought'), 'state') || ' | ' || pg_temp.finds(4, 'gaston') || ' | ' || pg_temp.roster(4, 707),
          'held | Gaston Roux | Gaston Roux', 'Gaston is found by the name he gave for the invoice, and the roster says it too, not the number of his guest record');
select is(pg_temp.finds(4, 'guest'), 'nobody', 'nobody is found by such a number');
update public.sessions set join_mode = 'request' where id = pg_temp.u(708);
select is(pg_temp.run_as(7, format('select public.class_reserve_v1(%L, %L)::text', pg_temp.u(101), pg_temp.u(708))),
          'ERR DKO08 request_needed', 'a class that asks first is not taken by a guest who holds a pass');
update public.sessions set join_mode = null where id = pg_temp.u(708);
update public.workspaces set feature_flags = feature_flags - 'sessionRequests' where id = pg_temp.u(101);
select is(pg_temp.f(pg_temp.act(4, 'session_check_in_v1', 1062, (pg_temp.b('gaston', 707)).id), 'state'), 'attended', 'the desk checks him in');
do $$ begin
  perform set_config('t.again', pg_temp.book(4, 1063, 708, 'gaston'), true);
end $$;
select is(pg_temp.f(current_setting('t.again'), 'state') || ' '
          || (select format('%s %s', count(*), min(e.sessions_left)) from public.session_entitlements e where e.member_id = pg_temp.m('gaston')),
          'booked 1 1', 'and books him again: the second class of the pass he bought');

-- ── a record that comes back ──
do $$ begin
  perform pg_temp.run_as(1, format('select public.billing_customer_archive_v1(%L, %L, false, 2)::text', pg_temp.u(101), pg_temp.m('archived')));
end $$;
select is(pg_temp.finds(4, 'alix') || ' ' || pg_temp.f(pg_temp.book(4, 1071, 702, 'archived'), 'state'), 'Alix Rocher booked',
          'a customer taken out of the archive is found and booked');

-- ── nothing opens for the customer ──
select is((select format('%s %s %s %s', m.status, m.user_id is null, m.is_admin or m.is_owner or m.is_kiosk, m.plan_id is null)
             from public.members m where m.id = pg_temp.m('nadia')), 'customer t f t', 'Nadia stays a customer: no login, no role, no plan');
select is(pg_temp.run_as(8, format('select count(*)::text from public.members where id in (%L, %L)', pg_temp.m('nadia'), pg_temp.m('mona'))), '1',
          'the members see the client of the desk and not her');
select is(pg_temp.run_as(7, format('select (public.is_member_of(%L) or public.has_permission(%L, ''makeReservations''))::text', pg_temp.u(101), pg_temp.u(101))),
          'false', 'Gaston, booked by the desk, is still no member and holds no right');
select throws_ok(format('insert into public.member_badges (workspace_id, member_id) values (%L, %L)', pg_temp.u(101), pg_temp.m('nadia')),
                 'DKU01', null, 'she holds no badge for a door');
select throws_ok(format('insert into public.reservations (workspace_id, member_id, starts_at, ends_at) values (%L, %L, now(), now() + interval ''1 hour'')',
                        pg_temp.u(101), pg_temp.m('nadia')), 'DKU01', null, 'and no booking of a desk or an office');
select is((select string_agg(p.oid::regprocedure::text, ', ') from pg_proc p
            where p.proname in ('session_bookable', 'session_person_name') and p.pronamespace = 'public'::regnamespace
              and (has_function_privilege('anon', p.oid, 'execute') or has_function_privilege('authenticated', p.oid, 'execute'))), null,
          'the question and the name are the server''s own: no client calls them');

select * from finish();
rollback;
