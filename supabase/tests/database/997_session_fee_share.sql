-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A teacher's fee as a share of what their class was worth, worked out by hand:
--   ten people: four places at 20.00, three uses of a pass at 23.00, three places given freely: 149.00, of which 60 % is
--   89.40, and 33.33 % for the second teacher 49.66.
--   20.00 credited before the confirmation: 129.00, 77.40. After it 20.00 more: 109.00, 65.40, which is 12.00 less; and once
--   more: 89.00, 53.40, which is 24.00 less than was confirmed.
-- The worth includes VAT. The classes are written as they stand once over; the rules, the statements and the shares of the
-- sales go through what a business runs. Rolled back.
begin;
select plan(84);

create function pg_temp.u(n int) returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-0997' || lpad(n::text, 8, '0'))::uuid $$;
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
-- the field [k] of an answer, or the refusal's code and reason
create function pg_temp.f(p text, k text) returns text language sql immutable as $f$
  select case when p like '{%' then p::jsonb #>> string_to_array(k, '.')
              when p like 'ERR % {%' then split_part(p, ' ', 2) || coalesce(' ' || (substr(p, position('{' in p))::jsonb ->> 'reason'), '')
              else p end
$f$;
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
-- a statement as the desk reads it
create function pg_temp.seen(p_supplier int, p_month int) returns jsonb language sql as $f$
  select public.session_fee_statement_json(pg_temp.st(p_supplier, p_month))
$f$;
-- a session's line in a statement: basis, share, worth, fee and what is not in it
create function pg_temp.said(p jsonb, p_session int) returns text language sql stable as $f$
  select concat_ws(' ', x ->> 'basis', x ->> 'share_points', x ->> 'worth_minor', x ->> 'fee_minor', x -> 'worth_missing' #>> '{}')
    from jsonb_array_elements(p -> 'lines') x where x ->> 'session_id' = pg_temp.u(p_session)::text and x ->> 'kind' = 'session'
$f$;
-- why a session is to settle, and what its worth waits for
create function pg_temp.waits(p jsonb, p_session int) returns text language sql stable as $f$
  select concat_ws(' ', x ->> 'reason', x -> 'worth_missing' #>> '{}') from jsonb_array_elements(p -> 'to_settle') x where x ->> 'session_id' = pg_temp.u(p_session)::text
$f$;
-- the confirmed sessions a statement names because their worth changed: the worth then and now, the fee paid and the fee it would be
create function pg_temp.changed(p jsonb) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', right(x ->> 'session_id', 3), x ->> 'worth_then', x ->> 'worth_now', x ->> 'fee_paid', x ->> 'fee_now'), ', '
                    order by x ->> 'session_id' collate "C")
    from jsonb_array_elements(p -> 'worth_changed') x
$f$;
create temp table kept (k text primary key, v text) on commit drop;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'share997-' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 3) n;
-- 1 the owner; 2 an admin who keeps the purchases and does not read the finances; 3 Emil teaches here
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, role_permissions, feature_flags) values
  (pg_temp.u(101), 'Studio 997', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"admin": ["managePurchases", "manageServices"], "member": []}',
   '{"services": true, "sessions": true, "sessionPasses": true, "invoiceCreditNotes": true, "standaloneInvoicing": true, "moneyTab": true, "purchases": true, "sessionFreelanceFees": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, managed_name, subscription_pct, overage_policy, origin)
select pg_temp.u(1000 + n), pg_temp.u(101), null, false, false, 'active', 'Customer ' || n, 0, 'blocked', 'invited' from generate_series(1, 10) n;
insert into public.sites (id, workspace_id, name, legal_id, country_code, is_default) values (pg_temp.u(251), pg_temp.u(101), 'Studio', '73282932000074', 'FR', true);
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(351), pg_temp.u(101), '1', 'Emil Yoga'), (pg_temp.u(352), pg_temp.u(101), '2', 'Noor Yoga'), (pg_temp.u(353), pg_temp.u(101), '3', 'Pia Yoga');
insert into public.services (id, workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, delivery) values
  (pg_temp.u(401), pg_temp.u(101), 'Yoga', 0, 60, 'class', 12, 'online'), (pg_temp.u(402), pg_temp.u(101), 'Pilates', 0, 60, 'class', 12, 'online');
insert into public.session_practitioners (id, workspace_id, display_name, member_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Emil', pg_temp.u(203)), (pg_temp.u(302), pg_temp.u(101), 'Noor', null), (pg_temp.u(303), pg_temp.u(101), 'Pia', null);
insert into public.session_practitioner_services (workspace_id, practitioner_id, service_id)
select pg_temp.u(101), pg_temp.u(p), pg_temp.u(s) from generate_series(301, 303) p, generate_series(401, 402) s;
insert into public.session_practitioner_engagements (id, workspace_id, practitioner_id, kind, valid_from, valid_until)
select pg_temp.u(500 + n), pg_temp.u(101), pg_temp.u(300 + n), 'contractor', pg_temp.m(6), null from generate_series(1, 3) n;
insert into public.session_practitioner_engagement_suppliers (engagement_id, workspace_id, supplier_id)
select pg_temp.u(500 + n), pg_temp.u(101), pg_temp.u(350 + n) from generate_series(1, 3) n;

-- ── the arithmetic ──────────────────────────────────────────────────────────────────────────────────────────────────
select is(public.session_fee_share(14900, 6000), 8940::bigint, '60 % of 149.00 is 89.40');
select is(public.session_fee_share(1, 5000), 1::bigint, 'half of the smallest unit is one');
select is(public.session_fee_share(1, 4999), 0::bigint, 'and less than half is none');
select is(public.session_fee_share(14900, 3333), 4966::bigint, '33.33 % of 149.00 is 49.66');
select is(public.session_fee_share(10000, 3333), 3333::bigint, 'and of 100.00 33.33');
select is(public.session_fee_share(14900, 0), 0::bigint, 'nothing of it is nothing');
select is(public.session_fee_share(14900, 10000), 14900::bigint, 'and all of it is all of it');
select is(public.session_fee_share(-500, 6000), 0::bigint, 'a fee is never below zero');

-- ── the rules ───────────────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, null, 'session', 2500, null, pg_temp.m(6), pg_temp.m(3) + 10)), 'basis'), 'session', 'Emil earns an amount per session at first');
insert into kept values ('rule', pg_temp.rule(1, pg_temp.r(501, null, 'share', 4200, '6000', pg_temp.m(3) + 10)));
select is((select concat_ws(' ', pg_temp.f(v, 'basis'), pg_temp.f(v, 'share_points'), pg_temp.f(v, 'amount_minor')) from kept where k = 'rule'), 'share 6000 0',
          'and from a day on 60 %, whose amount is none, whatever is sent');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, 402, 'hour', 3000, '6000', pg_temp.m(6))), 'share_points'), null, 'a rule by the hour has no share');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(502, null, 'hour', 3000, null, pg_temp.m(6))), 'basis'), 'hour', 'Noor is paid by the hour');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(502, 401, 'share', null, '3333', pg_temp.m(6))), 'share_points'), '3333', 'and for yoga 33.33 %');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, null, 'session', 1500, null, pg_temp.m(6))), 'amount_minor'), '1500', 'Pia earns an amount');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, 401, 'share', null, '10001', pg_temp.m(6))), 'x'), 'DKO18 share', 'a share is not more than the whole');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, 401, 'share', null, '-1', pg_temp.m(6))), 'x'), 'DKO18 share', 'nor below nothing');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, 401, 'share', null, '33.3', pg_temp.m(6))), 'x'), 'DKO18 share', 'it is a whole number of hundredths of a percent');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, 401, 'share', 2500, null, pg_temp.m(6))), 'x'), 'DKO18 share', 'and it is there');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(503, 401, 'day', 1, '6000', pg_temp.m(6))), 'x'), 'DKO18 basis', 'another kind of rule there is not');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, null, 'session', 2500, null, pg_temp.m(1))), 'x'), 'DKO18 rule_overlap', 'an amount and a share never run on the same day');
select is(pg_temp.rule(2, pg_temp.r(503, 401, 'share', null, '6000', pg_temp.m(6))), 'ERR DKN01', 'who does not read the finances sets no share');
select is(pg_temp.rule(3, pg_temp.r(501, 401, 'share', null, '6000', pg_temp.m(6))), 'ERR DKN01', 'nor does a teacher');
select throws_ok(format('insert into public.session_fee_rules (workspace_id, engagement_id, basis, amount_minor, currency, valid_from) values (%L, %L, ''share'', 0, ''EUR'', %L)',
  pg_temp.u(101), pg_temp.u(503), pg_temp.m(8)), '23514', null, 'a rule by share has its share');
select throws_ok(format('insert into public.session_fee_rules (workspace_id, engagement_id, basis, amount_minor, share_points, currency, valid_from) values (%L, %L, ''share'', 100, 6000, ''EUR'', %L)',
  pg_temp.u(101), pg_temp.u(503), pg_temp.m(8)), '23514', null, 'and no amount beside it');

-- ── the classes, written as they stand once over: no trigger is asked here ──────────────────────────────────────────
set local session_replication_role = replica;
create function pg_temp.co() returns uuid language sql stable as $$ select w.company_id from public.workspaces w where w.id = pg_temp.u(101) $$;
-- a class of an hour of the teachers named, each under the engagement 200 above them
create function pg_temp.class(p_id int, p_day date, p_service int, p_teachers int[], p_state text default 'completed', p_origin text default 'single',
                              p_price int default null) returns void language sql as $$
  insert into public.sessions (id, workspace_id, company_id, service_id, practitioner_id, engagement_id, starts_at, ends_at, occupied, capacity, origin, state,
                               state_reason, offered_price_minor, currency)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.co(), pg_temp.u(p_service), pg_temp.u(p_teachers[1]), pg_temp.u(p_teachers[1] + 200),
          pg_temp.at(p_day + time '10:00'), pg_temp.at(p_day + time '11:00'), tstzrange(pg_temp.at(p_day + time '10:00'), pg_temp.at(p_day + time '11:00')),
          12, p_origin, p_state, case when p_state = 'cancelled' then 'ill' end, p_price, case when p_price is not null then 'EUR' end);
  insert into public.session_leaders (workspace_id, company_id, session_id, practitioner_id, role, position, engagement_id)
  select pg_temp.u(101), pg_temp.co(), pg_temp.u(p_id), pg_temp.u(t.id), 'teacher', t.n - 1, pg_temp.u(t.id + 200) from unnest(p_teachers) with ordinality t(id, n) $$;
-- the customers p_first to p_last came
create function pg_temp.people(p_class int, p_first int, p_last int) returns void language sql as $$
  insert into public.session_bookings (workspace_id, company_id, session_id, member_id, state, cancel_deadline, created_datetime)
  select s.workspace_id, s.company_id, s.id, pg_temp.u(1000 + n), 'attended', s.starts_at - interval '12 hours', s.starts_at - interval '2 days'
    from public.sessions s, generate_series(p_first, p_last) n where s.id = pg_temp.u(p_class) $$;
do $do$ begin
  perform pg_temp.class(701, pg_temp.m(3) + 5, 401, '{301}'); perform pg_temp.people(701, 1, 1);
  perform pg_temp.class(702, pg_temp.m(3) + 12, 401, '{301,302}'); perform pg_temp.people(702, 1, 10);
  perform pg_temp.class(703, pg_temp.m(3) + 13, 402, '{301}'); perform pg_temp.people(703, 1, 1);
  perform pg_temp.class(704, pg_temp.m(3) + 14, 401, '{301}'); perform pg_temp.people(704, 8, 8);
  perform pg_temp.class(705, pg_temp.m(3) + 15, 401, '{301}', 'cancelled');
  perform pg_temp.class(706, pg_temp.m(3) + 16, 401, '{301}'); perform pg_temp.people(706, 1, 2);
  perform pg_temp.class(707, pg_temp.m(3) + 17, 401, '{301}', 'completed', 'single', 1000); perform pg_temp.people(707, 1, 2);
  perform pg_temp.class(708, pg_temp.m(3) + 18, 401, '{301}'); perform pg_temp.people(708, 1, 2);
  perform pg_temp.class(709, pg_temp.m(3) + 19, 401, '{301}'); perform pg_temp.people(709, 1, 2);
  perform pg_temp.class(710, pg_temp.m(3) + 20, 401, '{301}', 'completed', 'appointment', 6000); perform pg_temp.people(710, 1, 1);
  perform pg_temp.class(711, pg_temp.m(3) + 21, 401, '{301}', 'scheduled'); perform pg_temp.people(711, 1, 1);
  perform pg_temp.class(712, pg_temp.m(3) + 22, 402, '{302}'); perform pg_temp.people(712, 1, 1);
  perform pg_temp.class(721, pg_temp.m(2) + 5, 401, '{301}'); perform pg_temp.people(721, 1, 1);
  perform pg_temp.class(731, pg_temp.m(1) + 5, 401, '{301}'); perform pg_temp.people(731, 1, 1);
  perform pg_temp.class(741, pg_temp.m(3) + 5, 401, '{303}'); perform pg_temp.people(741, 1, 1);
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
  perform pg_temp.pass(2201, 5, 23000, 10); perform pg_temp.pass(2202, 6, 23000, 10); perform pg_temp.pass(2203, 7, 23000, 10);
  perform pg_temp.pass(2204, 8, null, 10); perform pg_temp.pass(2205, 9, null, 10); perform pg_temp.pass(2206, 10, null, 10);
  perform pg_temp.pass(2207, 1, 5900, null); perform pg_temp.pass(2208, 1, 10000, 10, 'unreadable');
  -- the deposit of the appointment is paid, and the rest of its price is on no invoice yet
  perform pg_temp.inv(2110, 2000);
  insert into public.session_deposits (workspace_id, company_id, session_id, booking_id, invoice_id, percent, amount_minor, currency, hold_until, state, settled_at)
  values (pg_temp.u(101), pg_temp.co(), pg_temp.u(710), pg_temp.place(710, 1), pg_temp.u(2110), 33, 2000, 'EUR', now(), 'paid', now());
end $do$;
set local session_replication_role = origin;
do $do$ begin
  perform pg_temp.settle(702, n, 2100 + n, 2000) from generate_series(1, 4) n;
  perform pg_temp.take(2196 + n, 702, n) from generate_series(5, 10) n;
  perform pg_temp.settle(703, 1, 2130, 9900); perform pg_temp.take(2204, 704, 8);
  perform pg_temp.take(2207, 706, 1); perform pg_temp.settle(706, 2, 2160, 2000);
  perform pg_temp.settle(707, 1, 2170, 1000);
  perform pg_temp.settle(708, 1, 2180, 3000, 'USD'); perform pg_temp.settle(708, 2, 2181, 1000);
  perform pg_temp.take(2208, 709, 1); perform pg_temp.settle(709, 2, 2190, 1000);
  perform pg_temp.settle(721, 1, 2121, 10000); perform pg_temp.settle(731, 1, 2131, 10000);
end $do$;

-- ── proposing ───────────────────────────────────────────────────────────────────────────────────────────────────────
insert into kept values ('p3', pg_temp.propose(1, 351, 3));
create function pg_temp.p3() returns jsonb language sql stable as $$ select v::jsonb -> 'statement' from kept where k = 'p3' $$;
select is(pg_temp.said(pg_temp.p3(), 702), 'share 6000 14900 8940 []', 'ten people, worth 149.00: at 60 % the class earns 89.40, once');
select is((select count(*)::int from jsonb_array_elements(pg_temp.p3() -> 'lines') x where x ->> 'session_id' = pg_temp.u(702)::text), 1, 'on one line');
select is(pg_temp.said(pg_temp.p3(), 701), 'session 2500', 'before the share began the amount per session counts, and no worth is read');
select is(pg_temp.said(pg_temp.p3(), 703), 'hour 3000', 'the rule of the service goes before the share of every service');
select is(pg_temp.said(pg_temp.p3(), 704), 'share 6000 0 0 []', 'a class given freely earns nothing and is complete');
select is(pg_temp.said(pg_temp.p3(), 705), '0', 'and so does one called off, by no rule');
select is(pg_temp.said(pg_temp.p3(), 706), 'share 6000 2000 1200 ["membership"]', 'a visit by membership is not in the worth, and the line says so');
select is(pg_temp.said(pg_temp.p3(), 708), 'share 6000 1000 600 ["other_currency"]', 'nor is what was paid in another currency');
select is(pg_temp.said(pg_temp.p3(), 709), 'share 6000 1000 600 ["unreadable"]', 'nor a sale nobody can share');
select is(pg_temp.waits(pg_temp.p3(), 707), 'worth_open ["to_pay"]', 'a class somebody has still to pay is to settle');
select is(pg_temp.waits(pg_temp.p3(), 710), 'worth_open ["not_invoiced"]', 'and so is one whose rest is not invoiced');
select is(pg_temp.waits(pg_temp.p3(), 711), 'not_closed', 'an open attendance is said first');
select is(pg_temp.p3() ->> 'total_minor', (2500 + 8940 + 3000 + 1200 + 600 + 600)::text, 'the total is the sum of the fees');
select is(pg_temp.p3() ->> 'worth_changed', '[]', 'no confirmed class has changed');
select is(pg_temp.said(pg_temp.propose(1, 352, 3)::jsonb -> 'statement', 702), 'share 3333 14900 4966 []', 'the second teacher has 33.33 % of the same worth');
select is(pg_temp.said(pg_temp.seen(352, 3), 712), 'hour 3000', 'and is paid by the hour for the other service');
select is((select l.rate_minor from public.session_fee_lines l where l.session_id = pg_temp.u(702) and l.practitioner_id = pg_temp.u(301)), 0::bigint,
          'a share has no rate in money');

-- ── before the confirmation ─────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.confirm(1, 351, 3, false), 'x'), 'DKO18 to_settle', 'a statement with classes to settle asks first');
do $do$ begin perform pg_temp.inv(2901, -2000, 'EUR', 2101); end $do$;
select is(pg_temp.f(pg_temp.confirm(1, 351, 3, true), 'x'), 'DK409 lines_changed', 'a refund since it was read: the classes changed');
select is(pg_temp.said(pg_temp.seen(351, 3), 702), 'share 6000 14900 8940 []', 'and the lines stay as they were read');
select is(pg_temp.said(pg_temp.propose(1, 351, 3)::jsonb -> 'statement', 702), 'share 6000 12900 7740 []', 'proposed anew, 129.00 earn 77.40');
select is(pg_temp.f(pg_temp.confirm(2, 351, 3, true), 'x'), 'ERR DKN01', 'who does not read the finances confirms nothing');
select is(pg_temp.f(pg_temp.confirm(1, 351, 3, true), 'answer'), 'done', 'the open classes are left open');
insert into kept values ('c3', (pg_temp.seen(351, 3) -> 'lines')::text);

-- ── after it ────────────────────────────────────────────────────────────────────────────────────────────────────────
do $do$ begin perform pg_temp.inv(2902, -2000, 'EUR', 2102); perform pg_temp.settle(707, 2, 2171, 1000); end $do$;
select is((pg_temp.seen(351, 3) -> 'lines')::text, (select v from kept where k = 'c3'), 'a refund after it changes nothing on the statement');
select is(pg_temp.seen(351, 3) ->> 'worth_changed', '[]', 'a confirmed statement names nothing to change');
insert into kept values ('p2', pg_temp.propose(1, 351, 2));
select is(pg_temp.changed((select v::jsonb -> 'statement' from kept where k = 'p2')), '702 12900 10900 7740 6540',
          'the next one names the class: 129.00 then, 109.00 now, 77.40 paid, 65.40 now');
select is((select concat_ws(' ', x ->> 'share_points', x ->> 'service_name', x ->> 'practitioner_name', (x ->> 'period_start')::date = pg_temp.m(3))
             from kept, jsonb_array_elements(v::jsonb #> '{statement,worth_changed}') x where k = 'p2'), '6000 Yoga Emil t', 'with its service, its teacher and its month');
select is(pg_temp.said(pg_temp.seen(351, 2), 707), 'share 6000 2000 1200 []', 'the class left open comes once everybody has paid');
select is(pg_temp.said(pg_temp.seen(351, 2), 721), 'share 6000 10000 6000 []', 'beside those of the month');
select is(pg_temp.changed(pg_temp.seen(352, 3)), null, 'the statement of another supplier names nothing');
create function pg_temp.take_over(p_month int, p_worth int, p_fee int) returns text language sql as $$
  select pg_temp.line(1, 351, p_month, jsonb_build_object('kind', 'correction', 'label', 'Worth changed', 'fee_minor', p_fee, 'worth_minor', p_worth, 'corrects_line_id',
    (select l.id from public.session_fee_lines l where l.session_id = pg_temp.u(702) and l.practitioner_id = pg_temp.u(301) and l.kind = 'session'))) $$;
select is(pg_temp.f(pg_temp.take_over(2, 12000, 7200), 'x'), 'DK409 lines_changed', 'a worth that is not the one of now is not taken over');
insert into kept values ('t1', pg_temp.take_over(2, 10900, 6540));
create function pg_temp.corrected(p_month int) returns text language sql as $$
  select string_agg(l.fee_minor || ' ' || l.worth_minor, ', ') from public.session_fee_lines l
   where l.statement_id = (pg_temp.st(351, p_month)).id and l.kind = 'correction' $$;
select is(pg_temp.corrected(2), '-1200 10900', 'taken over it is a correction of 12.00 less');
select is(pg_temp.changed((select v::jsonb -> 'statement' from kept where k = 't1')), null, 'and the class is no longer named');
do $do$ begin perform pg_temp.inv(2903, -2000, 'EUR', 2103); end $do$;
select is(pg_temp.changed(pg_temp.seen(351, 2)), '702 10900 8900 6540 5340', 'a second refund names it again, from what was taken over');
select is(pg_temp.f(pg_temp.take_over(2, 8900, 5340), 'answer'), 'done', 'it is taken over in place of the first');
select is(pg_temp.corrected(2), '-2400 8900', 'as one correction of 24.00 less');
do $do$ begin perform pg_temp.inv(2904, -1000, 'EUR', 2104); end $do$;
select is(pg_temp.changed(pg_temp.seen(351, 2)), '702 8900 7900 5340 4740', 'and a third refund names it once more');
select is(pg_temp.f(pg_temp.confirm(1, 351, 2, true), 'answer'), 'done', 'which holds up no confirmation');
select is(pg_temp.seen(351, 2) ->> 'total_minor', (6000 + 1200 - 2400)::text, 'the statement is what was read');
select is(pg_temp.changed(pg_temp.propose(1, 351, 1)::jsonb -> 'statement'), '702 8900 7900 5340 4740', 'the one after it names the class then');
do $do$ begin perform pg_temp.take_over(1, 7900, 4740); end $do$;
select is(pg_temp.corrected(1), '-600 7900', 'and takes 6.00 more off');
-- the last credit note was a mistake
select is(pg_temp.run_as(1, format('select public.void_invoice(%L)::text', pg_temp.u(2904))), '', 'a credit note is voided');
select is(pg_temp.changed(pg_temp.seen(351, 1)), '702 7900 8900 4740 5340', 'the worth it gave back is named');
select is(pg_temp.f(pg_temp.take_over(1, 8900, 5340), 'answer'), 'done', 'taking it over');
select is(pg_temp.corrected(1), null, 'takes the correction off again');
select is(pg_temp.changed(pg_temp.seen(351, 1)), null, 'and nothing is left to name');
-- by hand, with the amount a person decides
do $do$ begin perform pg_temp.inv(2905, -1000, 'EUR', 2104); end $do$;
select is(pg_temp.f(pg_temp.line(1, 351, 1, jsonb_build_object('kind', 'correction', 'label', 'As agreed', 'fee_minor', 5000, 'corrects_line_id',
    (select l.id from public.session_fee_lines l where l.session_id = pg_temp.u(702) and l.practitioner_id = pg_temp.u(301) and l.kind = 'session'))), 'answer'), 'done',
  'a person may pay another amount than the share');
select is(pg_temp.changed(pg_temp.seen(351, 1)), null, 'which settles the class too');

-- ── a rule that paid, and who reads ─────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, null, 'share', null, '7000', pg_temp.m(3) + 10) || jsonb_build_object('id', (select pg_temp.f(v, 'id') from kept where k = 'rule'))), 'x'),
          'DKO18 rule_used', 'the share of a rule that paid is not changed');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, null, 'share', null, '6000', pg_temp.m(3) + 10, pg_temp.m(0)) || jsonb_build_object('id', (select pg_temp.f(v, 'id') from kept where k = 'rule'))), 'share_points'),
          '6000', 'it is ended');
select is(pg_temp.f(pg_temp.rule(1, pg_temp.r(501, null, 'share', null, '7000', pg_temp.m(0))), 'share_points'), '7000', 'and another begins');
select is((select pg_temp.said(x, 702) from jsonb_array_elements(pg_temp.run_as(3, format('select public.session_fee_my_statements_v1(%L)::text', pg_temp.u(101)))::jsonb) x
            where (x ->> 'period_start')::date = pg_temp.m(3)), 'share 6000 12900 7740 []', 'Emil reads his own line with the worth it was reckoned from');
select is(pg_temp.run_as(3, format('select public.session_fee_statements_v1(%L, %L)::text', pg_temp.u(101), pg_temp.m(3))), 'ERR DKN01', 'and not the desk''s statements');
select is(pg_temp.run_as(2, format('select public.session_fee_statements_v1(%L, %L)::text', pg_temp.u(101), pg_temp.m(3))), 'ERR DKN01', 'nor does who keeps the purchases alone');
select is(pg_temp.run_as(2, format('select count(*)::text from public.session_fee_lines where workspace_id = %L', pg_temp.u(101))), '0', 'who reads no line of the table either');
select is((select count(*)::int from pg_proc p where p.pronamespace = 'public'::regnamespace
             and p.proname in ('session_fee_share', 'session_fee_worth', 'session_fee_worth_missing', 'session_fee_worth_changed', 'session_fee_sessions')
             and (has_function_privilege('authenticated', p.oid, 'execute') or has_function_privilege('anon', p.oid, 'execute'))), 0, 'no worth is asked for by an app');

-- ── a business without a share ──────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_fee_worth(p_session_id uuid, p_currency text) returns bigint language plpgsql stable security definer set search_path = public as $f$
begin raise exception 'read'; end $f$;
create or replace function public.session_fee_worth_missing(p_session_id uuid, p_currency text) returns text[] language plpgsql stable security definer set search_path = public as $f$
begin raise exception 'read'; end $f$;
select is(pg_temp.said(pg_temp.propose(1, 353, 3)::jsonb -> 'statement', 741), 'session 1500', 'a fee that is an amount reads no worth');
select is(pg_temp.f(pg_temp.confirm(1, 353, 3, false), 'answer'), 'done', 'nor does its confirmation');
select is(pg_temp.f(pg_temp.propose(1, 353, 2), 'answer'), 'done', 'nor the statement after it');
select is(pg_temp.propose(1, 351, 1), 'ERR P0001', 'a share does');

select * from finish();
rollback;
