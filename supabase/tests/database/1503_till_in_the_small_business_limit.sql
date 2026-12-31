-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The till in the turnover that a limit for small businesses is measured against. Berlin sells at the till and by invoice, Rennes goods and
-- services under the French limits, Kiel sells by invoice alone, Lyon sells services alone.
begin;
select plan(42);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select pg_temp.u(n),'00000000-0000-0000-0000-000000000000','authenticated','authenticated',n || '@smalllimit.test','',now(),now(),now() from generate_series(1, 3) n;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags)
select pg_temp.u(n), name, country, 'EUR', tz, pg_temp.u(1), 'prod', 'exempt', '{"moneyTab":true,"services":true,"invoicing":true,"counterReceipts":true}'
  from (values (101,'Berlin','DE','Europe/Berlin'),(102,'Rennes','FR','Europe/Paris'),(103,'Kiel','DE','Europe/Berlin'),(104,'Lyon','FR','Europe/Paris'),
               (105,'Nantes','FR','Europe/Paris'),(106,'Mainz','DE','Pacific/Auckland')) w(n, name, country, tz);
-- 1 owns every business, 2 is a plain member of Berlin, 3 belongs to none
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(101, 106) n;
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(301),pg_temp.u(101),pg_temp.u(2),false,false,'active');

-- a receipt with its lines, each net amount with what it was sold as (null: the line does not say)
create function pg_temp.receipt(p_ws int, p_id int, p_kind text, p_at timestamptz, p_lines jsonb, p_corrects int default null, p_currency text default 'EUR',
                                p_state text default 'finalized') returns void language plpgsql as $$
begin
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
  select pg_temp.u(p_id), pg_temp.u(p_ws), p_state, p_kind, p_currency, pg_temp.u(p_corrects), case when p_state = 'finalized' then 'R' || p_id end,
         case when p_state = 'finalized' then '{}'::jsonb end, sum((l->>0)::bigint), 0,
         case when p_state = 'finalized' then (select o.id from public.counter_country_operations o order by o.id limit 1) end,
         case when p_state = 'finalized' then p_at end
    from jsonb_array_elements(p_lines) l;
  insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
  select pg_temp.u(p_ws), pg_temp.u(p_id), n, 1, jsonb_strip_nulls(jsonb_build_object('vat_percent', 0, 'commercial', jsonb_build_object('supply', l->>1))),
         (l->>0)::bigint, 0, (l->>0)::bigint
    from jsonb_array_elements(p_lines) with ordinality x(l, n);
end $$;
-- an invoice with its lines, each amount with what it says it sold, paid at the moment it was issued: this file is about the till, and the day
-- of payment has a file of its own
create function pg_temp.invoice(p_ws int, p_id int, p_at timestamptz, p_lines jsonb, p_kind text default 'full', p_voided boolean default false,
                                p_currency text default 'EUR') returns void language plpgsql as $$
begin
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                              issuer_name, signature, kind, period, issued_at, vat_totals, voided_at)
  select pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(100 + p_ws), pg_temp.u(100 + p_ws), 'F' || p_id, 'Sold',
         jsonb_agg(jsonb_build_object('label', 'Sold', 'amount_cents', l->0, 'vat_percent', 0) || case when l->>1 is null then '{}'::jsonb
                   when l->>1 = 'service' then '{"commercial": {"supply": "general", "sells": "service"}}'::jsonb
                   else jsonb_build_object('commercial', jsonb_build_object('supply', l->>1)) end),
         sum((l->>0)::bigint), p_currency, 'M', 'W', 'M', 's', p_kind, null, p_at,
         jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'E', 'gross_cents', sum((l->>0)::bigint), 'net_cents', sum((l->>0)::bigint), 'vat_cents', 0)),
         case when p_voided then p_at end
    from jsonb_array_elements(p_lines) l;
  set local session_replication_role = replica;
  insert into public.invoice_matches(company_id, workspace_id, invoice_id, paid_cents, resolution, status, matched_at)
  select i.company_id, i.workspace_id, i.id, abs(i.total_cents), 'exact', 'confirmed', p_at from public.invoices i where i.id = pg_temp.u(p_id);
  set local session_replication_role = origin;
end $$;
create function pg_temp.answer(p_ws int, p_year int default 2026) returns jsonb language sql as $$
  select public.small_business_turnover_v1(pg_temp.u(p_ws), p_year) $$;
-- the sums of a year: everything, goods, services, and of these the till
create function pg_temp.sums(p_ws int, p_year int default 2026) returns text language sql as $$
  select concat_ws(' ', a->>'turnover_minor', a->>'goods_minor', a->>'services_minor', 'till', a->>'till_minor') from pg_temp.answer(p_ws, p_year) a $$;
-- a limit: what is measured, the day it was passed, the same without the till
create function pg_temp.lim(p_ws int, p_key text, p_year int default 2026) returns text language sql as $$
  select concat_ws(' ', l->>'measured_minor', coalesce(l->>'passed_on', '-'), coalesce(l->>'passed_on_invoices', '-'))
    from jsonb_array_elements(pg_temp.answer(p_ws, p_year)->'limits') l where l->>'key' = 'small_business_' || p_key $$;
create function pg_temp.be(p_user int) returns void language sql as $$
  select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true) $$;
select pg_temp.be(1);

-- ── the year begins on the clock of the business ─────────────────────────
select pg_temp.receipt(101, 601, 'sale', '2025-12-31 23:59+01', '[[100, "goods"]]');
select pg_temp.receipt(101, 602, 'sale', '2026-01-01 00:01+01', '[[1000, "goods"]]');
select is(pg_temp.sums(101, 2025), '100 100 0 till 100', 'a sale at 23:59 on 31 December counts in the old year');
select is(pg_temp.sums(101, 2026), '1000 1000 0 till 1000', 'a sale at 00:01 on 1 January counts in the new one');
select pg_temp.receipt(106, 603, 'sale', '2025-12-31 23:59+13', '[[100, "goods"]]');
select pg_temp.receipt(106, 604, 'sale', '2026-01-01 00:01+13', '[[1000, "goods"]]');
select pg_temp.invoice(106, 1000, '2026-01-01 00:01+13', '[[5000, "service"]]');
select is(pg_temp.sums(106, 2025) || ' | ' || pg_temp.sums(106, 2026), '100 100 0 till 100 | 6000 1000 5000 till 1000',
  'the clock is the one of the business, twelve hours ahead of the server''s, for receipts and invoices');

-- ── the day a limit was passed, only by the till ─────────────────────────
select pg_temp.invoice(101, 1001, '2026-02-10 10:00+01', '[[1500000, "service"]]');
select pg_temp.receipt(101, 605, 'sale', '2026-03-01 10:00+01', '[[999000, "general"]]');
select is(pg_temp.lim(101, 'next_year'), '2500000 - -', 'exactly at the limit is not passed');
select pg_temp.receipt(101, 606, 'sale', '2026-03-02 23:30+01', '[[1, "goods"]]');
select is(pg_temp.lim(101, 'next_year'), '2500001 2026-03-02 -', 'one cent more passes it, on the day of that receipt, and only because the till counts');
select is(pg_temp.lim(101, 'immediate'), '2500001 - -', 'the other limit has a day of its own');
select is(pg_temp.sums(101), '2500001 1001 2499000 till 1000001', 'the turnover is split into goods and services, with the part from the till');
select is((select string_agg(l->>'measures', ' ') from jsonb_array_elements(pg_temp.answer(101)->'limits') l), 'everything everything',
  'a country without a limit for goods measures everything by each limit');
select pg_temp.receipt(101, 607, 'correction', '2026-03-05 10:00+01', '[[999000, "general"]]', 605);
select is(pg_temp.sums(101), '1501001 1001 1500000 till 1001', 'a correction takes off what it corrects');
select is(pg_temp.lim(101, 'next_year'), '1501001 2026-03-02 -', 'a correction that brings the sum under the limit again does not undo the day it was passed');

-- ── what is no sale, and what is counted once ────────────────────────────
select pg_temp.receipt(101, 608, 'payment', '2026-03-06 10:00+01', '[[1500000, "service"]]');
select pg_temp.receipt(101, 609, 'sale', '2026-03-06 11:00+01', '[[700, "goods"]]', null, 'EUR', 'draft');
select is(pg_temp.sums(101), '1501001 1001 1500000 till 1001', 'an invoice paid at the till counts once, as the invoice, and a sale not finished does not count');
-- only a migration sets the mark of a return declared without the till, so its triggers rest while it is set
insert into public.vat_declarations(id, workspace_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count, created_by_name)
values (pg_temp.u(901), pg_temp.u(101), '2026-01-01', '2026-03-31', 'draft', '[]', 0, 0, 'EUR', 0, 'M');
alter table public.vat_declarations disable trigger user;
update public.vat_declarations set status = 'filed', till_left_out = true, submitted_at = '2026-04-10 10:00+02' where id = pg_temp.u(901);
alter table public.vat_declarations enable trigger user;
select is((select bool_and(r.left_out) from public.till_return_receipts(pg_temp.u(101), '2026-03-01', '2026-03-31') r) || ' ' || pg_temp.sums(101),
  'true 1501001 1001 1500000 till 1001', 'a sale a return left out counts for the limit all the same');

-- ── what cannot be counted is named ──────────────────────────────────────
select pg_temp.receipt(101, 610, 'sale', '2026-04-01 10:00+02', '[[300, "goods"]]', null, 'CHF');
select pg_temp.receipt(101, 611, 'sale', '2026-04-02 10:00+02', '[[400, null], [50, "goods"]]');
select pg_temp.receipt(101, 612, 'correction', '2026-04-03 10:00+02', '[[400, null]]', 611);
select pg_temp.invoice(101, 1002, '2026-04-04 10:00+02', '[[900, "service"]]', 'full', false, 'CHF');
select is(pg_temp.sums(101), '1501051 1051 1500000 till 1051', 'the other lines of such a receipt count');
select is((select string_agg(concat_ws(' ', n->>'kind', n->>'number', n->>'day', n->>'currency', n->>'amount_minor', n->>'reason'), ' | ' order by i)
             from jsonb_array_elements(pg_temp.answer(101)->'not_counted') with ordinality x(n, i)),
  'receipt R610 2026-04-01 CHF 300 currency | receipt R611 2026-04-02 EUR 400 kind | correction R612 2026-04-03 EUR -400 kind | invoice F1002 2026-04-04 CHF 900 currency',
  'another currency and a line that does not say what it was are named with their numbers');

-- ── a business without a till: the sums of before ────────────────────────
select pg_temp.invoice(103, 1011, '2026-01-01 00:30+01', '[[1000000, null], [200000, "goods"]]');
select pg_temp.invoice(103, 1012, '2026-05-01 10:00+02', '[[700000, "service"]]');
select pg_temp.invoice(103, 1013, '2026-05-02 10:00+02', '[[9000000, "service"]]', 'full', true);
select pg_temp.invoice(103, 1014, '2026-05-03 10:00+02', '[[1900000, "service"]]', 'settlement');
select pg_temp.invoice(103, 1015, '2026-05-04 10:00+02', '[[-300000, "service"]]');
select is(pg_temp.sums(103), '1600000 200000 1400000 till 0', 'neither a voided invoice nor a settlement counts, and a credit note is taken off');
select is(pg_temp.answer(103)->>'unsaid_minor', '1000000', 'an invoice line that does not say what it was counts as a service, and the answer says how much that is');
select is(pg_temp.answer(103)->'not_counted', '[]'::jsonb, 'nothing is left to name');
select pg_temp.invoice(103, 1016, '2026-06-01 23:30+02', '[[900001, "service"]]');
select is(pg_temp.lim(103, 'next_year'), '2500001 2026-06-01 2026-06-01', 'passed by invoices alone it was passed without the till too');

-- ── France: everything by the limits for goods, services by their own ────
select pg_temp.receipt(102, 620, 'sale', '2026-02-01 10:00+01', '[[3000000, "general"]]');
select pg_temp.receipt(102, 621, 'sale', '2026-03-01 10:00+01', '[[5500000, "goods"]]');
select is(pg_temp.lim(102, 'goods_next_year'), '8500000 - -', 'goods 55,000 and services 30,000 are exactly the limit of 85,000');
select pg_temp.receipt(102, 622, 'sale', '2026-04-01 10:00+02', '[[500000, "goods"]]');
select is(pg_temp.lim(102, 'goods_next_year'), '9000000 2026-04-01 -', 'goods 60,000 and services 30,000 pass 85,000 together');
select is(pg_temp.lim(102, 'next_year'), '3000000 - -', 'though the services alone do not pass their own limit');
select is(pg_temp.lim(102, 'goods_immediate') || ' | ' || pg_temp.lim(102, 'immediate'), '9000000 - - | 3000000 - -', 'nor either limit of the running year');
select is((select string_agg(concat_ws(' ', l->>'key', l->>'effect', l->>'measures', l->>'limit_minor', l->>'confirmed'), ' | ' order by i)
             from jsonb_array_elements(pg_temp.answer(102)->'limits') with ordinality x(l, i)),
  'small_business_goods_immediate immediate everything 9350000 true | small_business_goods_next_year next_year everything 8500000 true | '
  || 'small_business_immediate immediate services 4125000 true | small_business_next_year next_year services 3750000 true', 'each limit says what it measures');
select ok((select bool_and(l->>'source' like 'BOI-TVA-DECLA-40-10-10%checked 29 December 2026') from jsonb_array_elements(pg_temp.answer(102)->'limits') l),
  'and its source with the day it was checked');
select pg_temp.receipt(105, 630, 'sale', '2026-02-01 10:00+01', '[[1000000, "goods"]]');
select pg_temp.receipt(105, 631, 'sale', '2026-03-01 10:00+01', '[[3800000, "general"]]');
select is(pg_temp.lim(105, 'next_year') || ' | ' || pg_temp.lim(105, 'goods_next_year'), '3800000 2026-03-01 - | 4800000 - -',
  'goods 10,000 and services 38,000 pass the limit for services alone');
select pg_temp.invoice(104, 1021, '2026-02-01 10:00+01', '[[8600000, "service"]]');
select is((select string_agg(l->>'key', ' ' order by i) from jsonb_array_elements(pg_temp.answer(104)->'limits') with ordinality x(l, i)),
  'small_business_immediate small_business_next_year', 'who sells services alone has the limits for services alone');
select pg_temp.receipt(104, 640, 'sale', '2026-07-01 10:00+02', '[[100, "goods"]]');
select is(pg_temp.lim(104, 'goods_next_year'), '8600100 2026-07-01 -', 'the limits for goods hold from the first goods on');
select is(pg_temp.lim(104, 'next_year'), '8600000 2026-02-01 2026-02-01', 'and the day of the limit for services stays');

-- ── told once ────────────────────────────────────────────────────────────
create function pg_temp.told(p_ws int, p_key text) returns text language sql as $$
  select l->>'till_told' from jsonb_array_elements(pg_temp.answer(p_ws)->'limits') l where l->>'key' = 'small_business_' || p_key $$;
select is(pg_temp.told(101, 'next_year'), 'false', 'nobody has confirmed yet');
select pg_temp.be(2);
select throws_ok($$select public.small_business_till_told_v1(pg_temp.u(101), 2026, 'small_business_next_year')$$, 'DKN01', null, 'without manageBilling nobody confirms');
select throws_ok($$select pg_temp.answer(101)$$, 'DKN01', null, 'and without viewFinances nobody reads the turnover');
select pg_temp.be(3);
select throws_ok($$select pg_temp.answer(101)$$, 'DKN01', null, 'nor does somebody from outside');
select pg_temp.be(1);
select throws_ok($$select public.small_business_till_told_v1(pg_temp.u(103), 2026, 'small_business_next_year')$$, 'DKN02', null, 'a limit passed by invoices has nothing to confirm');
select throws_ok($$select public.small_business_till_told_v1(pg_temp.u(101), 2026, 'small_business_immediate')$$, 'DKN02', null, 'nor has a limit that was not passed');
select throws_ok($$select pg_temp.answer(101, null)$$, 'DKN02', null, 'a year is asked for');
select lives_ok($$select public.small_business_till_told_v1(pg_temp.u(101), 2026, 'small_business_next_year')$$, 'who manages billing confirms');
select lives_ok($$select public.small_business_till_told_v1(pg_temp.u(101), 2026, 'small_business_next_year')$$, 'twice does no harm');
select is((select concat_ws(' ', count(*), min(limit_key), bool_and(created_by_user = pg_temp.u(1))) from public.small_business_till_told where workspace_id = pg_temp.u(101)),
  '1 small_business_next_year t', 'one row says which limit, and who');
select is(pg_temp.told(101, 'next_year') || ' ' || pg_temp.told(101, 'immediate'), 'true false', 'it is told for that limit alone');
select is(pg_temp.lim(101, 'next_year'), '1501051 2026-03-02 -', 'and what the limit says stays');
set local role authenticated;
select throws_ok($$insert into public.small_business_till_told(workspace_id, year, limit_key) values (pg_temp.u(101), 2026, 'x')$$, '42501', null, 'nobody writes the table itself');
reset role;

select is(
  (select string_agg(coalesce(public.sold_line_kind(l), '-'), ' ' order by n)
     from jsonb_array_elements('[{"sells": "goods"}, {"sells": "service"}, {"commercial": {"sells": "goods"}},
                                 {"commercial": {"deposit": {"for": "goods"}}}, {"commercial": {"supply": "general"}}, {}]') with ordinality x(l, n)),
  'goods service goods goods general -', 'what a line says it sold, wherever it says it');

select * from finish();
rollback;
