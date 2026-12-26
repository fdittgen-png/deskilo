-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What the classes earned: the share of a sale each use takes, what is left of it, and the three amounts beside each other.
--
-- Worked out by hand.
--   A pass of ten at 100.00 used four times: 4 x 10.00 = 40.00, left 60.00.
--   100.00 over three: 33.33, 33.33 and, for the last, all that is left: 33.34.
--   100.00 over ten, two used, 40.00 credited: left 40.00 over 8, the next use is worth 5.00.
--   100.00 over four, three used (75.00), 60.00 credited: 25.00 out of what is left, 35.00 back from the newest: -25.00, -10.00.
--   The day of ten people, 20 November: four places at 20.00 paid that day (80.00), three uses of passes of 230.00 for ten
--   (69.00), three places given freely (0.00): worth 149.00.
--   The week of 9 November: 33 places at 20.00 (660.00) and a membership of 59.00: invoices 719.00.
begin;
select plan(49);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000994' || lpad(n::text, 5, '0'))::uuid $$;
-- A time of the wall clock in Paris.
create function pg_temp.at(p_local timestamp) returns timestamptz language sql immutable as $$ select p_local at time zone 'Europe/Paris' $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'money' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, environment, feature_flags)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 5 end), 'dev',
       '{"workspaceOverview": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business; 2 reads the analytics and the lists; 3 reads the lists and the people, not the analytics;
-- 4 reads the analytics, the lists and the people; 5 owns the other business
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '', 0, 'blocked', 'founder'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active', '', 0, 'blocked', 'invited'),
  (pg_temp.u(299), pg_temp.u(102), pg_temp.u(5), true, true, 'active', '', 0, 'blocked', 'founder');
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(252), pg_temp.u(101), 'analyst', array['viewAnalytics', 'viewRoster']),
  (pg_temp.u(253), pg_temp.u(101), 'desk', array['viewRoster', 'viewPersonalData']),
  (pg_temp.u(254), pg_temp.u(101), 'lead', array['viewAnalytics', 'viewFinances']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(250 + n), pg_temp.u(200 + n) from generate_series(2, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(301), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'on_site'),
  (pg_temp.u(302), pg_temp.u(101), 'Pilates', 0, 60, 'class', 10, 'on_site');
insert into public.session_rooms (id, workspace_id, name, kind, capacity) values
  (pg_temp.u(401), pg_temp.u(101), 'Room A', 'yoga', 12), (pg_temp.u(402), pg_temp.u(101), 'Room B', 'yoga', 12);
insert into public.session_practitioners (id, workspace_id, display_name) values
  (pg_temp.u(501), pg_temp.u(101), 'Ana'), (pg_temp.u(502), pg_temp.u(101), 'Ben'), (pg_temp.u(503), pg_temp.u(101), 'Cleo');
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from unnest(array[501, 502, 503]) p, unnest(array[301, 302]) s;
-- fourteen customers without an account
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin)
select pg_temp.u(1000 + n), pg_temp.u(101), null, false, false, 'active', 'Secret Name ' || n, 0, 'blocked', 'invited' from generate_series(1, 14) n;

-- The classes are written as they stand once over: no trigger is asked here.
set local session_replication_role = replica;
create function pg_temp.co(p_ws int) returns uuid language sql stable as $$ select w.company_id from public.workspaces w where w.id = pg_temp.u(p_ws) $$;
-- A class of an hour, given by the teachers named; the first of them leads it.
create function pg_temp.class(p_id int, p_at timestamp, p_service int, p_room int, p_teachers int[], p_capacity int,
                              p_state text default 'completed', p_origin text default 'single', p_ws int default 101) returns void language sql as $$
  insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, room_id, starts_at, ends_at, occupied, capacity, origin, state)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_service), pg_temp.u(p_teachers[1]),
          case when p_room is not null then pg_temp.u(p_room) end, pg_temp.at(p_at), pg_temp.at(p_at) + interval '1 hour',
          tstzrange(pg_temp.at(p_at), pg_temp.at(p_at) + interval '1 hour'), p_capacity, p_origin, p_state);
  insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position)
  select pg_temp.u(p_ws), pg_temp.co(p_ws), pg_temp.u(p_id), pg_temp.u(t.id), 'teacher', t.n - 1 from unnest(p_teachers) with ordinality t(id, n) $$;
-- The customers p_first to p_last of a class, booked two days before it, all in one state.
create function pg_temp.people(p_class int, p_first int, p_last int, p_state text) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, waiting_position, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + n), p_state, case when p_state = 'waiting' then n end,
         case when p_state <> 'waiting' then s.starts_at - interval '12 hours' end, s.starts_at - interval '2 days'
    from public.sessions s, generate_series(p_first, p_last) n where s.id = pg_temp.u(p_class) $$;
-- One customer who cancelled that long before the start; a negative time is after it.
create function pg_temp.left_class(p_class int, p_n int, p_before interval, p_late boolean, p_side text, p_had_place boolean default true) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, cancelled_at, cancelled_late, cancelled_side, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + p_n), 'cancelled', s.starts_at - p_before, p_late, p_side,
         case when p_had_place then s.starts_at - interval '12 hours' end, s.starts_at - interval '2 days'
    from public.sessions s where s.id = pg_temp.u(p_class) $$;
-- When a customer's place in a class was asked for.
create function pg_temp.booked_before(p_class int, p_n int, p_before interval) returns void language sql as $$
  update public.session_bookings b set created_datetime = s.starts_at - p_before
    from public.sessions s where s.id = pg_temp.u(p_class) and b.session_id = s.id and b.member_id = pg_temp.u(1000 + p_n) and b.state <> 'cancelled' $$;
do $$ begin
  perform pg_temp.class(701, '2026-10-05 09:00', 301, 401, '{501}', 12); perform pg_temp.people(701, 1, 10, 'attended');
  perform pg_temp.class(702, '2026-10-06 09:00', 301, 401, '{501}', 12); perform pg_temp.people(702, 1, 10, 'attended');
  perform pg_temp.class(703, '2026-10-07 09:00', 301, 401, '{501}', 12); perform pg_temp.people(703, 1, 10, 'attended');
  perform pg_temp.class(704, '2026-10-08 09:00', 301, 401, '{501}', 12); perform pg_temp.people(704, 1, 10, 'attended');
  perform pg_temp.class(711, '2026-11-09 09:00', 301, 401, '{501}', 12); perform pg_temp.people(711, 1, 11, 'attended');
  perform pg_temp.class(712, '2026-11-10 09:00', 301, 401, '{501}', 12); perform pg_temp.people(712, 1, 11, 'attended');
  perform pg_temp.class(713, '2026-11-11 09:00', 302, 402, '{502}', 12); perform pg_temp.people(713, 1, 11, 'attended');
  perform pg_temp.class(721, '2026-11-20 10:00', 301, 401, '{501}', 12); perform pg_temp.people(721, 1, 10, 'attended');
  perform pg_temp.class(731, '2026-12-01 10:00', 301, 401, '{501}', 12); perform pg_temp.people(731, 1, 6, 'attended');
  -- one teacher has seven places in the week, one of them in Pilates; the other six people, all in Pilates
  perform pg_temp.class(741, '2026-12-07 09:00', 301, 401, '{501}', 12); perform pg_temp.people(741, 1, 6, 'attended');
  perform pg_temp.class(742, '2026-12-08 11:00', 302, 402, '{501}', 12); perform pg_temp.people(742, 1, 1, 'attended');
  perform pg_temp.class(743, '2026-12-08 09:00', 302, 402, '{502}', 12); perform pg_temp.people(743, 1, 6, 'attended');
  perform pg_temp.class(732, '2026-12-02 10:00', 302, 402, '{503}', 12); perform pg_temp.people(732, 1, 2, 'attended');
end $$;

-- An invoice of one line; with p_of a credit note of that much of it.
create function pg_temp.inv(p_id int, p_minor int, p_at timestamp, p_currency text default 'EUR', p_of int default null) returns void language sql as $$
  insert into public.invoices (id, workspace_id, company_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, credit_of_invoice_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(101), pg_temp.u(201), pg_temp.u(201), 'M-' || p_id, 'Classes',
          jsonb_build_array(jsonb_build_object('amount_cents', p_minor, 'commercial', jsonb_strip_nulls(jsonb_build_object(
            'line_id', pg_temp.u(p_id + 50000), 'credits_line_id', pg_temp.u(p_of + 50000),
            'amounts', jsonb_build_object('gross_minor', case when p_id = 2090 then 'unreadable' else p_minor::text end))))),
          p_minor, p_currency, 'Somebody', 'Studio', 'Owner', 'sig', pg_temp.at(p_at), pg_temp.u(p_of)) $$;
-- A pass of a customer, sold by the invoice of the same number, or granted when p_minor is null.
create function pg_temp.pass(p_id int, p_n int, p_minor int, p_sessions int, p_at timestamp default '2026-10-01 10:00') returns void language plpgsql as $$
begin
  if p_minor is not null then perform pg_temp.inv(p_id, p_minor, p_at); end if;
  insert into public.session_entitlements (id, workspace_id, company_id, member_id, product_id, product, sessions_left, valid_from, state,
                                           source_kind, source_line_id, source_invoice_id, granted_by_member_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(101), pg_temp.u(1000 + p_n), pg_temp.u(601),
          jsonb_build_object('kind', case when p_sessions is null then 'membership' else 'pass' end, 'name', 'Pass', 'sessions', p_sessions),
          p_sessions, '2026-10-01', 'active', case when p_minor is null then 'grant' else 'sale' end,
          case when p_minor is not null then pg_temp.u(p_id + 50000) end, case when p_minor is not null then pg_temp.u(p_id) end,
          case when p_minor is null then pg_temp.u(201) end);
end $$;
create function pg_temp.place(p_class int, p_n int) returns uuid language sql stable as $$
  select b.id from public.session_bookings b where b.session_id = pg_temp.u(p_class) and b.member_id = pg_temp.u(1000 + p_n) $$;
-- A use as session_entitlement_take writes it: first the pass, then the use.
create function pg_temp.take(p_pass int, p_class int, p_n int) returns void language sql as $$
  update public.session_entitlements set sessions_left = sessions_left - 1 where id = pg_temp.u(p_pass);
  insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
  select pg_temp.u(101), pg_temp.u(p_pass), b.id, '2026-10-01', 1 from (select pg_temp.place(p_class, p_n) as id) b;
  update public.session_bookings b set paid_kind = 'session_entitlement', paid_ref = u.id
    from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'used' and b.id = pg_temp.place(p_class, p_n) $$;
-- The place of a customer settled by an invoice of its own.
create function pg_temp.settle(p_class int, p_n int, p_inv int, p_minor int, p_at timestamp, p_currency text default 'EUR') returns void language plpgsql as $$
begin
  perform pg_temp.inv(p_inv, p_minor, p_at, p_currency);
  update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.u(p_inv) where id = pg_temp.place(p_class, p_n);
end $$;
-- The shares of a pass in the order they were written.
create function pg_temp.shares(p_pass int) returns bigint[] language sql stable as $$
  select array_agg(a.amount_minor order by a.ord) from public.session_sale_allocations a where a.entitlement_id = pg_temp.u(p_pass) $$;
create function pg_temp.rest(p_pass int) returns bigint language sql stable as $$
  select s.left_minor from public.session_sale_state(pg_temp.u(101), pg_temp.u(p_pass), null) s $$;
create function pg_temp.sales(p_from timestamp, p_to timestamp, p_cut text default null, p_by text default null, p_value text default null) returns jsonb language sql stable as $$
  select public.kpi_session_sales(pg_temp.u(101), pg_temp.at(p_from), pg_temp.at(p_to), p_cut, p_by, p_value) $$;
create function pg_temp.login(p_n int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_n), 'role', 'authenticated')::text, true) $$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into public.session_entitlement_products (id, workspace_id, company_id, kind, name, sessions, validity_days, price_minor, currency)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.co(101), 'session_pass', 'Pass', 10, 365, 10000, 'EUR');
select pg_temp.pass(2001, 1, 10000, 10), pg_temp.pass(2002, 2, 10000, 3), pg_temp.pass(2003, 3, 10000, 10), pg_temp.pass(2004, 4, 10000, 4),
       pg_temp.pass(2005, 5, 10000, 3), pg_temp.pass(2090, 6, 10000, 10), pg_temp.pass(2007, 7, null, 5), pg_temp.pass(2008, 8, 5900, null, '2026-11-09 08:00');
set local session_replication_role = origin;

-- ── the share of a use ──
select pg_temp.take(2001, 701, 1), pg_temp.take(2001, 702, 1), pg_temp.take(2001, 703, 1), pg_temp.take(2001, 704, 1);
select is(pg_temp.shares(2001), '{1000,1000,1000,1000}', 'a pass of ten at 100.00 used four times is worth 40.00');
select is(pg_temp.rest(2001), 6000::bigint, 'and 60.00 of it are sold, not used');
select pg_temp.take(2002, 701, 2), pg_temp.take(2002, 702, 2), pg_temp.take(2002, 703, 2);
select is(pg_temp.shares(2002), '{3333,3333,3334}', '100.00 over three: the last use takes all that is left');
select is(pg_temp.rest(2002), 0::bigint, 'nothing is left of it');
select pg_temp.take(2003, 701, 3), pg_temp.take(2003, 702, 3);
select pg_temp.inv(3003, -4000, '2026-10-06 12:00', 'EUR', 2003);
select is(pg_temp.rest(2003), 4000::bigint, 'a refund comes first out of what is left');
select pg_temp.take(2003, 703, 3);
select is(pg_temp.shares(2003), '{1000,1000,500}', 'and the next use shares what is left then');
select pg_temp.take(2004, 701, 4), pg_temp.take(2004, 702, 4), pg_temp.take(2004, 703, 4);
create temp table before_refund as select pg_temp.u(0) as id, (select sum(a.amount_minor) from public.session_sale_allocations a where a.day < '2026-11-01') as october;
select pg_temp.inv(3004, -6000, '2026-12-10 12:00', 'EUR', 2004);
select is(pg_temp.shares(2004), '{2500,2500,2500,-2500,-1000}', 'what is credited beyond it is taken back from the newest uses');
select is(pg_temp.rest(2004), 0::bigint, 'the rows and the rest make the line less its credits');
select is((select sum(a.amount_minor) from public.session_sale_allocations a where a.day < '2026-11-01'), (select october from before_refund)::numeric,
          'the month of the classes does not change');
select pg_temp.take(2005, 701, 5), pg_temp.take(2005, 702, 5);
update public.session_entitlement_uses set state = 'given_back', given_back_at = now() where booking_id = pg_temp.place(701, 5);
update public.session_entitlements set sessions_left = sessions_left + 1 where id = pg_temp.u(2005);
select is(pg_temp.shares(2005), '{3333,3333,-3333}', 'a use given back takes its share back');
select is((select a.day from public.session_sale_allocations a where a.entitlement_id = pg_temp.u(2005) and a.kind = 'given_back'),
          (now() at time zone 'Europe/Paris')::date, 'dated the day it is given back once the class is over');
select pg_temp.take(2005, 703, 5), pg_temp.take(2005, 704, 5);
select is(pg_temp.shares(2005), '{3333,3333,-3333,3333,3334}', 'the sessions that came back share what came back');
select lives_ok($$ select pg_temp.take(2090, 701, 6) $$, 'a sale nobody can read refuses no use');
select is((select a.basis || a.amount_minor from public.session_sale_allocations a where a.entitlement_id = pg_temp.u(2090)), 'open0', 'the use stands open');
select ok(pg_temp.take(2008, 701, 8) is null and pg_temp.shares(2008) is null, 'a membership without a number of sessions has no share per visit');
select throws_ok($$ update public.session_sale_allocations set amount_minor = 1 $$, 'DKO08', null, 'a share is never changed');
select is(has_table_privilege('authenticated', 'public.session_sale_allocations', 'select'), false, 'no client reads the shares');

-- ── the day of ten people ──
set local session_replication_role = replica;
select pg_temp.pass(2011, 5, 23000, 10), pg_temp.pass(2012, 6, 23000, 10), pg_temp.pass(2013, 7, 23000, 10),
       pg_temp.pass(2014, 8, null, 5), pg_temp.pass(2015, 9, null, 5), pg_temp.pass(2016, 10, null, 5);
set local session_replication_role = origin;
select pg_temp.settle(721, n, 2100 + n, 2000, '2026-11-20 09:30') from generate_series(1, 4) n;
select pg_temp.take(2006 + n, 721, n) from generate_series(5, 10) n;
set local session_replication_role = replica;
insert into public.invoice_match_payments (workspace_id, company_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at)
select pg_temp.u(101), pg_temp.co(101), pg_temp.u(2100 + n), gen_random_uuid(), 2000, 'exact', pg_temp.at('2026-11-20 09:45') from generate_series(1, 4) n;
-- ── the week, and two currencies in December ──
select pg_temp.settle(710 + c, n, 2200 + c * 20 + n, 2000, '2026-11-09 08:30') from generate_series(1, 3) c, generate_series(1, 11) n;
set local session_replication_role = origin;
update public.session_bookings b set paid_ref = b.paid_ref where b.session_id in (pg_temp.u(711), pg_temp.u(712), pg_temp.u(713));
select pg_temp.settle(731, n, 2300 + n, 1500, '2026-12-01 09:00', case n when 6 then 'USD' else 'EUR' end) from generate_series(1, 6) n;
select pg_temp.settle(732, n, 2320 + n, 1000, '2026-12-02 09:00') from generate_series(1, 2) n;

select pg_temp.settle(741, n, 2340 + n, 1000, '2026-12-07 09:00') from generate_series(1, 6) n;
select pg_temp.settle(742, 1, 2351, 1100, '2026-12-08 09:00');
select pg_temp.settle(743, n, 2360 + n, 1000, '2026-12-08 09:00') from generate_series(1, 6) n;
create function pg_temp.teachers(p_answer jsonb) returns jsonb language sql stable as $$
  select jsonb_agg(p ->> 'key' order by p ->> 'key') from jsonb_array_elements(coalesce(p_answer -> 'parts', p_answer #> '{currencies,0,parts}')) p $$;
create function pg_temp.held(p_by text default null, p_value text default null) returns jsonb language sql stable as $$
  select public.kpi_sessions(pg_temp.u(101), pg_temp.at('2026-12-07'), pg_temp.at('2026-12-14'), 'practitioner', p_by, p_value) $$;
create function pg_temp.behind(p_measure text default 'value', p_after int default 0, p_limit int default 100) returns jsonb language sql stable as $$
  select public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-12-07'), pg_temp.at('2026-12-14'), p_measure, null, null, p_after, p_limit) $$;
grant execute on all functions in schema pg_temp to authenticated;

select pg_temp.login(1);
set local role authenticated;

-- ── teachers are counted under the filter that is asked ──
select is(pg_temp.teachers(pg_temp.held()), jsonb_build_array(pg_temp.u(501), pg_temp.u(502)), 'over the week both teachers have customers enough');
select is(pg_temp.teachers(pg_temp.sales('2026-12-07', '2026-12-14', 'practitioner')), jsonb_build_array(pg_temp.u(501), pg_temp.u(502), 'not_allocated'),
          'and so for the amounts, beside a credit of no single class');
select is(pg_temp.held('service', pg_temp.u(302)::text) -> 'parts', '[]'::jsonb, 'in Pilates one has a single customer: neither teacher is told apart');
select is(pg_temp.held('service', pg_temp.u(302)::text) -> 'others', 'null'::jsonb, 'and everybody together is no part of its own');
select is(pg_temp.teachers(pg_temp.sales('2026-12-07', '2026-12-14', 'practitioner', 'service', pg_temp.u(302)::text)), '["others"]'::jsonb,
          'the amounts in Pilates stand among the others');
select is(pg_temp.sales('2026-12-07', '2026-12-14', 'practitioner', 'hour', '11') -> 'reasons', '["group_too_small"]'::jsonb,
          'at eleven there is one customer: the teachers are withheld');

-- ── the rows name the class for whoever may read the people ──
select is((select count(*) from jsonb_array_elements(pg_temp.behind() -> 'rows') r
            where r ->> 'session_id' = pg_temp.u(742)::text and (r ->> 'at')::timestamptz = pg_temp.at('2026-12-08 11:00')), 1::bigint,
          'who may read the people reads the class and its time');

select is(public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-12-07'), pg_temp.at('2026-12-14'), 'value', 'hour', '11'),
          '{"rows": [], "next": null, "withheld": true}'::jsonb, 'where the teachers are withheld, so is what each class was worth');

-- ── two weeks: the third teacher has two customers and stands with the next smallest ──
create function pg_temp.weeks(p_by text default null, p_value text default null) returns jsonb language sql stable as $$
  select public.kpi_sessions(pg_temp.u(101), pg_temp.at('2026-12-01'), pg_temp.at('2026-12-14'), 'practitioner', p_by, p_value) $$;
create function pg_temp.worth(p_after int default 0, p_limit int default 100) returns jsonb language sql stable as $$
  select public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-12-01'), pg_temp.at('2026-12-14'), 'value', null, null, p_after, p_limit) $$;
select is(pg_temp.teachers(pg_temp.weeks()), jsonb_build_array(pg_temp.u(502)), 'one teacher is named, two are the others');
select is(pg_temp.teachers(pg_temp.weeks('service', pg_temp.u(301)::text)), null, 'in Yoga one of them has six customers and stays among the others');
select is((select bool_or(pg_temp.teachers(pg_temp.weeks('weekday', d::text)) ? pg_temp.u(501)::text) from generate_series(1, 7) d), false,
          'and on every day of the week');
select is(pg_temp.teachers(pg_temp.sales('2026-12-01', '2026-12-14', 'practitioner', 'service', pg_temp.u(301)::text)), '["others"]'::jsonb, 'and so for the amounts');
select is((select jsonb_agg(distinct r -> 'session_id') from jsonb_array_elements(pg_temp.worth() -> 'rows') r where not (r ->> 'day_only')::boolean),
          jsonb_build_array(pg_temp.u(743)), 'the rows name the class of the teacher who is named');
select ok((select bool_and(r ->> 'session_id' is null and (r ->> 'at')::timestamptz = date_trunc('day', (r ->> 'at')::timestamptz at time zone 'Europe/Paris') at time zone 'Europe/Paris'
                           and r ->> 'service' <> '' and (r ->> 'amount_minor')::int > 0)
             from jsonb_array_elements(pg_temp.worth() -> 'rows') r where (r ->> 'day_only')::boolean),
          'a class of the others has its service, its day and its amount');
select is((select jsonb_agg(r order by n) from generate_series(0, 20) n, jsonb_array_elements(pg_temp.worth(n, 1) -> 'rows') r), pg_temp.worth() -> 'rows',
          'and the pages follow one another');
select is((pg_temp.sales('2026-11-20', '2026-11-21') #> '{currencies,0}') - 'parts' - 'not_used_minor',
          '{"currency": "EUR", "invoiced_minor": 8000, "received_minor": 8000, "value_minor": 14900, "not_allocated_minor": 0}'::jsonb,
          'the day of ten people: 80.00 invoiced and received, worth 149.00');
select is((pg_temp.sales('2026-11-09', '2026-11-16') #> '{currencies,0}') - 'parts' - 'not_used_minor',
          '{"currency": "EUR", "invoiced_minor": 71900, "received_minor": 0, "value_minor": 66000, "not_allocated_minor": 5900}'::jsonb,
          'the week: invoices 719.00, a membership of 59.00 not allocated');
select is((select jsonb_object_agg(coalesce(nullif(p ->> 'name', ''), p ->> 'key'), p -> 'invoiced_minor')
             from jsonb_array_elements(pg_temp.sales('2026-11-09', '2026-11-16', 'service') #> '{currencies,0,parts}') p),
          '{"Yoga": 44000, "Pilates": 22000, "not_allocated": 5900}'::jsonb, 'by service, what is of no one service stands apart');
select is((select jsonb_agg(array[c ->> 'currency', c ->> 'invoiced_minor']) from jsonb_array_elements(pg_temp.sales('2026-12-01', '2026-12-02') -> 'currencies') c),
          '[["EUR", "7500"], ["USD", "1500"]]'::jsonb, 'two currencies are two answers');
select is((select jsonb_agg(distinct p ->> 'key') from jsonb_array_elements(pg_temp.sales('2026-12-01', '2026-12-03', 'practitioner') #> '{currencies,0,parts}') p),
          '["others"]'::jsonb, 'a teacher with two customers is not told apart, and neither is the next, or the rest would give them away');
select is(pg_temp.sales('2026-12-01', '2026-12-03', null, 'practitioner', pg_temp.u(503)::text) -> 'reasons', '["group_too_small"]'::jsonb,
          'asked for by name, the amounts are withheld');
select is(pg_temp.sales('2026-11-01', '2026-11-08') -> 'reasons', '["nothing_sold"]'::jsonb, 'nothing sold is none, not 0');
select ok(pg_temp.sales('2026-10-01', '2026-11-01') -> 'reasons' ? 'worth_open', 'a use nobody could work out makes the figure partial');
select is(jsonb_array_length(public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-11-20'), pg_temp.at('2026-11-21'), 'value') -> 'rows'), 10,
          'the ten shares stand behind the worth');
select ok(public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-11-20'), pg_temp.at('2026-11-21'), 'value')::text !~ 'Secret', 'without a customer''s name');
select ok(public.bi_query_batch_v1(pg_temp.u(101), jsonb_build_array(jsonb_build_object('metric_id', 'sessions.value', 'version', 1, 'function', 'kpi_session_sales',
            'from', pg_temp.at('2026-11-20'), 'to', pg_temp.at('2026-11-21'))))::text ~ '14900', 'the batch answers it');
select pg_temp.login(2);
select throws_ok($$ select pg_temp.sales('2026-11-20', '2026-11-21') $$, '42501', null, 'without viewFinances no amount');
select throws_ok($$ select public.kpi_session_sale_rows_v1(pg_temp.u(101), pg_temp.at('2026-11-20'), pg_temp.at('2026-11-21'), 'value') $$, '42501', null, 'nor in the rows');
select pg_temp.login(4);
select throws_ok($$ select pg_temp.sales('2026-11-20', '2026-11-21', 'practitioner') $$, 'DKN01', null, 'without viewPersonalData no teacher');
select is(pg_temp.sales('2026-11-20', '2026-11-21') #>> '{currencies,0,value_minor}', '14900', 'the finances alone read the amounts');
select throws_ok($$ select pg_temp.behind() $$, 'DKN01', null, 'without viewPersonalData what each class was worth is refused');
select is((select jsonb_build_array(count(*), count(r ->> 'number'), count(r ->> 'session_id')) from jsonb_array_elements(pg_temp.behind('invoiced') -> 'rows') r),
          '[14, 14, 0]'::jsonb, 'the documents have their number, and no class');
reset role;
select * from finish();
rollback;
