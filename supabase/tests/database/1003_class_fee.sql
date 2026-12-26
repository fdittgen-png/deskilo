-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The fee of a class beside what the class was worth, worked out by hand:
--   ten people: four places at 20.00, three uses of a pass at 23.00, three places given freely: 149.00. Emil has 60 % of it,
--   89.40. Noor is paid 30.00 an hour, 25.00 for fifty minutes. Sol earns 15.00 a class.
-- The classes are written as they stand once over; the rules, the statements and the shares of the sales go through what a
-- business runs. Every class has a day of its own, so that a day's rows are the rows of one class. Rolled back.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-1003' || lpad(n::text, 8, '0'))::uuid $$;
create function pg_temp.at(p timestamp) returns timestamptz language sql immutable as $$ select p at time zone 'Europe/Paris' $$;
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
-- the first day of the month [n] months ago
create function pg_temp.m(n int) returns date language sql stable as $f$
  select (date_trunc('month', public.workspace_today(pg_temp.u(101))::timestamp) - make_interval(months => n))::date
$f$;
create function pg_temp.st(p_supplier int, n int) returns public.session_fee_statements language sql stable as $f$
  select t from public.session_fee_statements t where t.supplier_id = pg_temp.u(p_supplier) and t.period_start = pg_temp.m(n)
$f$;
create function pg_temp.rule(n int, p_rule jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_rule_save_v1(%L, %L, %L)::text', pg_temp.u(101), gen_random_uuid(), p_rule))
$f$;
create function pg_temp.r(p_engagement int, p_service int, p_basis text, p_amount bigint, p_share text, p_from date, p_until date default null) returns jsonb language sql stable as $f$
  select jsonb_build_object('engagement_id', pg_temp.u(p_engagement), 'service_id', pg_temp.u(p_service), 'basis', p_basis, 'amount_minor', p_amount,
                            'share_points', p_share::jsonb, 'valid_from', p_from, 'valid_until', p_until)
$f$;
create function pg_temp.propose(n int, p_supplier int, p_month int) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_propose_v1(%L, %L, %L, %L)::text', pg_temp.u(101), pg_temp.u(p_supplier),
    pg_temp.m(p_month) + 9, gen_random_uuid()))
$f$;
create function pg_temp.line(n int, p_supplier int, p_month int, p_line jsonb) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_line_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), (t).id, (t).revision,
    gen_random_uuid(), p_line)) from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;
create function pg_temp.confirm(n int, p_supplier int, p_month int, p_leave boolean) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.session_fee_statement_confirm_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(101), (t).id,
    (t).revision, gen_random_uuid(), p_leave)) from (select pg_temp.st(p_supplier, p_month) as t) x
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'fee1003-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 6) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags)
select pg_temp.u(n), 'Studio ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 101 then 1 else 6 end),
       '{"workspaceOverview": true, "workspaceStatus": true, "services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "customRoles": true,
         "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}'
  from unnest(array[101, 102]) n;
-- 1 owns the business, 6 the other one. 2 reads everything but manages no purchases; 3 manages them and reads no finances;
-- 4 may do both and reads no people; 5 has every right the fee asks for
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin)
select pg_temp.u(200 + n), pg_temp.u(case n when 6 then 102 else 101 end), pg_temp.u(n), n in (1, 6), n in (1, 6), 'active', '', 0, 'blocked',
       case when n in (1, 6) then 'founder' else 'invited' end from generate_series(1, 6) n;
insert into public.workspace_roles (id, workspace_id, key, permissions) values
  (pg_temp.u(252), pg_temp.u(101), 'reader', array['viewAnalytics', 'viewRoster', 'viewPersonalData', 'viewFinances']),
  (pg_temp.u(253), pg_temp.u(101), 'buyer', array['viewAnalytics', 'viewRoster', 'viewPersonalData', 'managePurchases']),
  (pg_temp.u(254), pg_temp.u(101), 'books', array['viewAnalytics', 'viewRoster', 'viewFinances', 'managePurchases']),
  (pg_temp.u(255), pg_temp.u(101), 'manager', array['viewAnalytics', 'viewRoster', 'viewPersonalData', 'viewFinances', 'managePurchases']);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select pg_temp.u(101), pg_temp.u(250 + n), pg_temp.u(200 + n) from generate_series(2, 5) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin)
select pg_temp.u(1000 + n), pg_temp.u(101), null, false, false, 'active', 'Customer ' || n, 0, 'blocked', 'invited' from generate_series(1, 16) n;
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values (pg_temp.u(251), pg_temp.u(101), 'Studio', '73282932000074', 'FR', true);
insert into public.suppliers (id, workspace_id, supplier_number, name)
select pg_temp.u(350 + n), pg_temp.u(101), n::text, 'Supplier ' || n from generate_series(1, 4) n;
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'online');
-- 301 to 304 are sent by a supplier, Pia (303) without an agreed fee; Quin is employed; with Tom nothing is agreed
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Emil', null), (pg_temp.u(302), pg_temp.u(101), 'Noor', null), (pg_temp.u(303), pg_temp.u(101), 'Pia', null),
  (pg_temp.u(304), pg_temp.u(101), 'Sol', null), (pg_temp.u(305), pg_temp.u(101), 'Quin', pg_temp.u(202)), (pg_temp.u(306), pg_temp.u(101), 'Tom', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(401) from generate_series(301, 306) p;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until)
select pg_temp.u(500 + n), pg_temp.u(101), pg_temp.u(300 + n), case n when 5 then 'employee' else 'contractor' end, pg_temp.m(6), null from generate_series(1, 5) n;
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
select pg_temp.u(500 + n), pg_temp.u(101), pg_temp.u(350 + n) from generate_series(1, 4) n;
insert into public.session_practitioner_engagement_members (engagement_id, workspace_id, member_id) values (pg_temp.u(505), pg_temp.u(101), pg_temp.u(202));
do $do$ begin
  perform pg_temp.rule(1, pg_temp.r(501, null, 'share', null, '6000', pg_temp.m(6)));
  perform pg_temp.rule(1, pg_temp.r(502, null, 'hour', 3000, null, pg_temp.m(6)));
  perform pg_temp.rule(1, pg_temp.r(504, null, 'session', 1500, null, pg_temp.m(6)));
end $do$;
select is((select string_agg(r.basis, ' ' order by r.basis collate "C") from public.session_fee_rules r where r.workspace_id = pg_temp.u(101)), 'hour session share',
          'three fees are agreed: a share, an hour, a class');

-- ── the classes, written as they stand once over: no trigger is asked here ──────────────────────────────────────────
set local session_replication_role = replica;
create function pg_temp.co() returns uuid language sql stable as $$ select w.company_id from public.workspaces w where w.id = pg_temp.u(101) $$;
-- the day of class [n]: 702 is given on the third of the month three months ago
create function pg_temp.day(n int) returns date language sql stable as $$ select pg_temp.m(3) + n - 700 $$;
-- a class of the teachers named, each under the engagement 200 above them; one below nothing is given under none
create function pg_temp.class(p_id int, p_teachers int[], p_day date default null, p_hour int default 10, p_minutes int default 60, p_state text default 'completed',
                              p_reason text default 'ill', p_price int default null) returns void language sql as $$
  with c as (select pg_temp.at(coalesce(p_day, pg_temp.day(p_id)) + make_time(p_hour, 0, 0)) as a, pg_temp.at(coalesce(p_day, pg_temp.day(p_id)) + make_time(p_hour, 0, 0)) + make_interval(mins => p_minutes) as b)
  insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, engagement_id, starts_at, ends_at, occupied, capacity, origin, state,
                               state_reason, offered_price_minor, currency)
  select pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(), pg_temp.u(401), pg_temp.u(abs(p_teachers[1])),
         case when p_teachers[1] between 1 and 305 then pg_temp.u(p_teachers[1] + 200) end, c.a, c.b, tstzrange(c.a, c.b),
         12, 'single', p_state, case when p_state = 'cancelled' then p_reason end, p_price, case when p_price is not null then 'EUR' end from c;
  insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position, engagement_id)
  select pg_temp.u(101), pg_temp.co(), pg_temp.u(p_id), pg_temp.u(abs(t.id)), 'teacher', t.n - 1, case when t.id between 1 and 305 then pg_temp.u(t.id + 200) end
    from unnest(p_teachers) with ordinality t(id, n) $$;
-- the customers p_first to p_last came
create function pg_temp.people(p_class int, p_first int, p_last int) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + n), 'attended', s.starts_at - interval '12 hours', s.starts_at - interval '2 days'
    from public.sessions s, generate_series(p_first, p_last) n where s.id = pg_temp.u(p_class) $$;
do $do$ begin
  perform pg_temp.class(702, '{301}');
  perform pg_temp.class(703, '{302}', p_minutes => 50);
  perform pg_temp.class(704, '{301,302}');
  perform pg_temp.class(705, '{305}');
  perform pg_temp.class(706, '{301,305}');
  perform pg_temp.class(707, '{301,303}');
  perform pg_temp.class(708, '{304}', p_state => 'scheduled');
  perform pg_temp.class(709, '{301}', p_price => 1000);
  perform pg_temp.class(710, '{302}');
  perform pg_temp.class(711, '{304}');
  perform pg_temp.class(712, '{301,302}', p_state => 'cancelled');
  perform pg_temp.class(713, '{304}', p_state => 'cancelled', p_reason => 'entry_changed');
  perform pg_temp.class(714, '{306}');
  perform pg_temp.class(715, '{304,-302}');
  perform pg_temp.class(716, '{305}', p_state => 'cancelled');
  perform pg_temp.people(n, 1, 10) from unnest(array[702, 703, 704, 705, 706, 707, 708, 709, 710, 711, 714, 715]) n;
  -- a teacher alone with three customers
  perform pg_temp.class(717, '{304}'); perform pg_temp.people(717, 1, 3);
  -- one day of three classes: one of ten people, and two of three each, whose teachers stand together
  perform pg_temp.class(718, '{301}'); perform pg_temp.people(718, 1, 10);
  perform pg_temp.class(719, '{304}', pg_temp.day(718), 12); perform pg_temp.people(719, 11, 13);
  perform pg_temp.class(720, '{302}', pg_temp.day(718), 14); perform pg_temp.people(720, 14, 16);
end $do$;
-- an invoice of one line; with p_of a credit note of that much of it
create function pg_temp.inv(p_id int, p_minor int, p_currency text default 'EUR', p_of int default null, p_gross text default null) returns void language sql as $$
  insert into public.invoices (id, workspace_id, company_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name,
                               workspace_name, issuer_name, signature, issued_at, credit_of_invoice_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(), pg_temp.u(201), pg_temp.u(201), 'S-' || p_id, 'Classes',
          jsonb_build_array(jsonb_build_object('amount_cents', p_minor, 'commercial', jsonb_strip_nulls(jsonb_build_object(
            'line_id', pg_temp.u(p_id + 50000), 'credits_line_id', pg_temp.u(p_of + 50000),
            'amounts', jsonb_build_object('gross_minor', coalesce(p_gross, p_minor::text)))))),
          p_minor, p_currency, 'Somebody', 'Studio', 'Owner', 'sig', now(), pg_temp.u(p_of)) $$;
-- a pass of a customer, sold by the invoice of the same number, or given freely when p_minor is null
create function pg_temp.pass(p_id int, p_n int, p_minor int, p_sessions int, p_gross text default null) returns void language plpgsql as $$
begin
  if p_minor is not null then perform pg_temp.inv(p_id, p_minor, 'EUR', null, p_gross); end if;
  insert into public.session_entitlements (id, workspace_id, company_id, member_id, product_id, product, sessions_left, valid_from, state,
                                           source_kind, source_line_id, source_invoice_id, granted_by_member_id)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(), pg_temp.u(1000 + p_n), pg_temp.u(601),
          jsonb_build_object('kind', case when p_sessions is null then 'membership' else 'pass' end, 'name', 'Pass', 'sessions', p_sessions),
          p_sessions, pg_temp.m(4), 'active', case when p_minor is null then 'grant' else 'sale' end,
          case when p_minor is not null then pg_temp.u(p_id + 50000) end, case when p_minor is not null then pg_temp.u(p_id) end,
          case when p_minor is null then pg_temp.u(201) end);
end $$;
create function pg_temp.place(p_class int, p_n int) returns uuid language sql stable as $$
  select b.id from public.session_bookings b where b.session_id = pg_temp.u(p_class) and b.member_id = pg_temp.u(1000 + p_n) $$;
-- a use as session_entitlement_take writes it: first the pass, then the use
create function pg_temp.take(p_pass int, p_class int, p_n int) returns void language sql as $$
  update public.session_entitlements set sessions_left = sessions_left - 1 where id = pg_temp.u(p_pass);
  insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
  select pg_temp.u(101), pg_temp.u(p_pass), pg_temp.place(p_class, p_n), pg_temp.m(3), 1;
  update public.session_bookings b set paid_kind = 'session_entitlement', paid_ref = u.id
    from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'used' and b.id = pg_temp.place(p_class, p_n) $$;
-- the place of a customer settled by an invoice of its own
create function pg_temp.settle(p_class int, p_n int, p_inv int, p_minor int, p_currency text default 'EUR') returns void language plpgsql as $$
begin
  perform pg_temp.inv(p_inv, p_minor, p_currency);
  update public.session_bookings set paid_kind = 'invoice', paid_ref = pg_temp.u(p_inv) where id = pg_temp.place(p_class, p_n);
end $$;
insert into public.session_entitlement_products (id, workspace_id, company_id, kind, name, sessions, validity_days, price_minor, currency)
values (pg_temp.u(601), pg_temp.u(101), pg_temp.co(), 'session_pass', 'Pass', 10, 365, 23000, 'EUR');
do $do$ begin
  perform pg_temp.pass(2196 + n, n, case when n < 8 then 23000 end, 10) from generate_series(5, 10) n;
end $do$;
set local session_replication_role = origin;
do $do$ begin
  perform pg_temp.settle(702, n, 2100 + n, 2000) from generate_series(1, 4) n;
  perform pg_temp.take(2196 + n, 702, n) from generate_series(5, 10) n;
  perform pg_temp.settle(704, 1, 2140, 2000); perform pg_temp.settle(706, 1, 2160, 2000);
  perform pg_temp.settle(709, 1, 2190, 1000); perform pg_temp.settle(718, 1, 2180, 2000);
  perform pg_temp.settle(717, 1, 2170, 2000); perform pg_temp.settle(719, 11, 2191, 2000); perform pg_temp.settle(720, 14, 2192, 2000);
end $do$;

-- the rows of the day of class [p_class], as person [n] reads them
create function pg_temp.rows(n int, p_class int, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(n, format('select public.kpi_session_rows_v1(%L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.at(pg_temp.day(p_class)::timestamp),
    pg_temp.at((pg_temp.day(p_class) + 1)::timestamp)))
$f$;
-- the row of class [p_class] among those of the day of class [p_day]
create function pg_temp.row(n int, p_class int, p_day int default null) returns jsonb language sql as $f$
  select x from jsonb_array_elements(pg_temp.rows(n, coalesce(p_day, p_class))::jsonb -> 'rows') x where x ->> 'session_id' = pg_temp.u(p_class)::text
$f$;
-- its fee: the amount and the currency; "none" when the class is there and the key is not
create function pg_temp.fee(n int, p_class int, p_day int default null) returns text language sql as $f$
  select case when r ? 'fee' then concat_ws(' ', r #>> '{fee,amount_minor}', r #>> '{fee,currency}') when r is not null then 'none' end
    from (select pg_temp.row(n, p_class, p_day) as r) x
$f$;
-- what the same class was worth, as the page of the amounts reads it
create function pg_temp.worth(n int, p_class int) returns bigint language sql as $f$
  select sum((x ->> 'amount_minor')::bigint)::bigint from jsonb_array_elements(pg_temp.run_as(n, format('select public.kpi_session_sale_rows_v1(%L, %L, %L, ''value'')::text',
    pg_temp.u(101), pg_temp.at(pg_temp.day(p_class)::timestamp), pg_temp.at((pg_temp.day(p_class) + 1)::timestamp)))::jsonb -> 'rows') x
   where x ->> 'session_id' = pg_temp.u(p_class)::text
$f$;

-- ── who reads it ────────────────────────────────────────────────────────────────────────────────────────────────────
select is(concat_ws(' ', pg_temp.worth(5, 702), pg_temp.fee(5, 702)), '14900 8940 EUR', 'ten people, worth 149.00, and beside it the fee of 89.40');
select is((select count(*)::int from jsonb_array_elements(pg_temp.rows(5, 702)::jsonb -> 'rows') x where x ? 'fee'), 1, 'said once for the class');
select is(pg_temp.fee(1, 702), '8940 EUR', 'the owner reads the same');
select is(pg_temp.fee(2, 702), 'none', 'without the purchases there is no fee');
select is(pg_temp.worth(2, 702), 14900::bigint, 'and the worth stands as before');
select is(pg_temp.fee(3, 702), 'none', 'nor without the finances');
select is(pg_temp.fee(4, 702), 'none', 'nor for who does not see who taught');
select is(pg_temp.row(2, 702), pg_temp.row(5, 702) - 'fee', 'everything else in the row is the same');
select is(pg_temp.fee(2, 702) || pg_temp.fee(5, 702), 'none8940 EUR', 'whoever asked before changes nothing');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"sessionFreelanceFees": false}' where id = pg_temp.u(101); end $do$;
select is(pg_temp.fee(5, 702), 'none', 'with the fees of teachers off there is none');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"sessionFreelanceFees": true, "purchases": false}' where id = pg_temp.u(101); end $do$;
select is(pg_temp.fee(5, 702), 'none', 'nor with the purchases off');
do $do$ begin update public.workspaces set feature_flags = feature_flags || '{"purchases": true}' where id = pg_temp.u(101); end $do$;
select is(pg_temp.fee(5, 702), '8940 EUR', 'and on again it is back');

-- ── what it is ──────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.fee(5, 703), '2500 EUR', 'fifty minutes at 30.00 an hour are 25.00');
select is(pg_temp.fee(5, 711), '1500 EUR', 'an amount per class is that amount');
select is(pg_temp.fee(5, 704), '4200 EUR', 'two teachers are one sum: 12.00 and 30.00');
select is(pg_temp.fee(5, 705), 'none', 'somebody employed has no fee');
select is(pg_temp.fee(5, 714), 'none', 'nor has somebody nothing is agreed with');
select is(pg_temp.fee(5, 706), '1200 EUR', 'beside somebody employed the fee of the other one stands alone');
select is(pg_temp.fee(5, 707), 'none', 'one of two without the amount the contract asks for: no half of a sum');
select is(pg_temp.fee(5, 715), 'none', 'one of two under no contract yet: none either');
select is(pg_temp.fee(5, 708), 'none', 'a class whose attendance is open has none yet');
select is(pg_temp.fee(5, 709), 'none', 'nor one somebody has still to pay');
select is(public.session_fee_of_class(pg_temp.u(712)), '{"amount_minor": 0, "currency": "EUR"}'::jsonb, 'a class called off earns nothing');
select is(public.session_fee_of_class(pg_temp.u(713)), null, 'one the timetable replaced is no class of its own');
select is(public.session_fee_of_class(pg_temp.u(716)), null, 'called off with somebody employed, there is no fee to say');

-- ── a small group ───────────────────────────────────────────────────────────────────────────────────────────────────
select is(public.session_fee_of_class(pg_temp.u(717)), '{"amount_minor": 1500, "currency": "EUR"}'::jsonb, 'a class of three people has a fee');
select is(pg_temp.fee(5, 717), 'none', 'that the rows do not say');
select is(concat_ws(', ', pg_temp.fee(5, 718, 718), pg_temp.fee(5, 719, 718), pg_temp.fee(5, 720, 718)), '1200 EUR, none, none',
          'of three teachers in a day only the one who is named has a fee beside their class');

-- ── the same as the statement ───────────────────────────────────────────────────────────────────────────────────────
create function pg_temp.line_id(p_class int, p_teacher int) returns uuid language sql stable as $$
  select l.id from public.session_fee_lines l where l.kind = 'session' and l.session_id = pg_temp.u(p_class) and l.practitioner_id = pg_temp.u(p_teacher) $$;
do $do$ begin perform pg_temp.propose(5, 352, 3); end $do$;
select is((select l.fee_minor from public.session_fee_lines l where l.id = pg_temp.line_id(703, 302)), 2500::bigint, 'the statement proposed says what the row says');
-- the class nobody has said the contract of is left out
do $do$ begin perform pg_temp.confirm(5, 352, 3, true); end $do$;
select is((pg_temp.st(352, 3)).state, 'confirmed', 'it is confirmed');
do $do$ begin update public.session_fee_rules set amount_minor = 9900 where engagement_id = pg_temp.u(502); end $do$;
select is(pg_temp.fee(5, 710), '3000 EUR', 'a rate changed later changes nothing in what was confirmed');
select is(pg_temp.fee(5, 704), '4200 EUR', 'nor in the sum of two teachers');
do $do$ begin
  perform pg_temp.propose(5, 352, 2);
  perform pg_temp.line(5, 352, 2, jsonb_build_object('kind', 'correction', 'label', 'Longer', 'fee_minor', 3500, 'corrects_line_id', pg_temp.line_id(710, 302)));
end $do$;
select is((select l.fee_minor from public.session_fee_lines l where l.corrects_line_id = pg_temp.line_id(710, 302)), 500::bigint, 'a correction of 5.00 is proposed');
select is(pg_temp.fee(5, 710), '3000 EUR', 'and counts for nothing yet');
do $do$ begin perform pg_temp.confirm(5, 352, 2, true); end $do$;
select is(pg_temp.fee(5, 710), '3500 EUR', 'once it is confirmed the fee is 35.00');

-- ── currencies ──────────────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin
  set local session_replication_role = replica;
  update public.workspaces set currency_code = 'GBP' where id = pg_temp.u(101);
  set local session_replication_role = origin;
end $do$;
select is(pg_temp.fee(5, 710), '3500 EUR', 'a fee stands in the currency it was confirmed in');
select is(pg_temp.fee(5, 704), 'none', 'and no sum is made of a fee without an agreed amount in the currency of today');

-- ── who gets nothing ────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.rows(6, 702), 'ERR 42501', 'the owner of another business reads nothing here');
select is(pg_temp.rows(6, 702, 102)::jsonb -> 'rows', '[]'::jsonb, 'and has no such class');
create function pg_temp.assistant() returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(5), 'role', 'authenticated', 'aal', 'aal2', 'client_id', 'assistant')::text, true);
  v := public.session_fee_readable(pg_temp.u(101))::text;
  begin
    v := v || ' ' || public.kpi_session_rows_v1(pg_temp.u(101), pg_temp.at(pg_temp.day(702)::timestamp), pg_temp.at(pg_temp.day(703)::timestamp))::text;
  exception when others then v := v || ' ' || sqlstate; end;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
select is(pg_temp.assistant(), 'false 42501', 'an assistant of somebody with every right gets neither the fee nor the rows');
select is((select string_agg(p.proname, ' ' order by p.proname collate "C") from pg_proc p
            where p.pronamespace = 'public'::regnamespace
              and p.proname in ('session_fee_reckoning', 'session_fee_suppliers', 'session_fee_of_class', 'session_fee_readable', 'session_fee_sessions')
              and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), null, 'no app calls what reckons');

select * from finish();
rollback;
