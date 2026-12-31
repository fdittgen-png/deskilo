-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What no year counts for the limit for small businesses: goods delivered, or money that came in, under a rule that asks for the day of the
-- invoice, for an invoice of the first year of a rule that asks for the day of delivery or of payment. Lyon sells goods and services, Nice inside
-- the Union, Lille and Bonn are paid before they invoice; Bremen looks at a year without a turn, Graz has no rule.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@paidlimit.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags,invoice_legal)
select pg_temp.u(n), name, country, 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', 'exempt', '{"moneyTab":true,"services":true,"invoicing":true}', '{}'::jsonb
  from (values (121, 'Lyon', 'FR'), (122, 'Bremen', 'DE'), (123, 'Graz', 'AT'), (124, 'Nice', 'FR'), (125, 'Lille', 'FR'), (126, 'Bonn', 'DE')) w(n, name, country);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(121, 126) n;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- an invoice: each line is [cents, commercial facts, category of its VAT]; [p_says] is what it states of its VAT, 'payment' with goods at their delivery;
-- without it the invoice takes what the business chose
create function pg_temp.invoice(p_ws int, p_id int, p_at timestamptz, p_lines jsonb, p_says text default 'payment', p_currency text default 'EUR', p_credits int default null) returns void language sql as $$
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                              issuer_name, signature, kind, period, issued_at, vat_totals, legal_snapshot, settles, credit_of_invoice_id)
  select pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(100 + p_ws), pg_temp.u(100 + p_ws), 'F' || p_id, 'Sold',
         jsonb_agg(jsonb_build_object('label', 'Sold', 'amount_cents', l->0, 'vat_percent', 0, 'vat_category', l->>2, 'commercial', l->1)), sum((l->>0)::bigint), p_currency, 'M', 'W', 'M', 's', 'full', null, p_at,
         jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'E', 'gross_cents', sum((l->>0)::bigint), 'net_cents', sum((l->>0)::bigint), 'vat_cents', 0)),
         case when p_says is not null then jsonb_build_object('seller_country', 'FR', 'vat_exigibility', p_says)
           || case p_says when 'payment' then '{"vat_exigibility_goods": "delivery"}'::jsonb else '{}'::jsonb end end, '[]'::jsonb, pg_temp.u(p_credits)
    from jsonb_array_elements(p_lines) l $$;
-- what came in for an invoice: [at, cents] for each payment; what is confirmed may be more than the payments say
create function pg_temp.paid(p_ws int, p_id int, p_payments jsonb, p_confirmed int default null, p_status text default 'confirmed', p_written_off boolean default false)
returns void language plpgsql as $$
begin
  set local session_replication_role = replica;
  insert into public.invoice_matches(company_id, workspace_id, invoice_id, paid_cents, resolution, status, matched_at, writeoff_at)
  select (select i.company_id from public.invoices i where i.id = pg_temp.u(p_id)), pg_temp.u(p_ws), pg_temp.u(p_id), coalesce(p_confirmed, sum((p->>1)::int)), 'exact', p_status, max((p->>0)::timestamptz),
         case when p_written_off then max((p->>0)::timestamptz) end from jsonb_array_elements(p_payments) p;
  insert into public.invoice_match_payments(company_id, workspace_id, invoice_id, payment_ledger_id, amount_cents, resolution, matched_at, booked_at)
  select (select i.company_id from public.invoices i where i.id = pg_temp.u(p_id)), pg_temp.u(p_ws), pg_temp.u(p_id), gen_random_uuid(), (p->>1)::int, 'exact', (p->>0)::timestamptz, (p->>0)::timestamptz
    from jsonb_array_elements(p_payments) p where p_status = 'confirmed' and (p->>1)::int > 0;
  set local session_replication_role = origin;
end $$;
create function pg_temp.answer(p_ws int, p_year int default 2026) returns jsonb language sql as $$
  select public.small_business_turnover_v1(pg_temp.u(p_ws), p_year) $$;
-- the sums of a year: everything, goods, services, and what is open
create function pg_temp.sums(p_ws int, p_year int default 2026) returns text language sql as $$
  select concat_ws(' ', a->>'turnover_minor', a->>'goods_minor', a->>'services_minor', 'open', a->>'unpaid_minor', a->>'unpaid_count') from pg_temp.answer(p_ws, p_year) a $$;
-- the invoices named for a year with their amounts, then their sum
create function pg_temp.between(p_ws int, p_year int default 2026) returns text language sql as $$
  select coalesce((select string_agg((b->>'number') || ' ' || (b->>'amount_minor'), ', ') from jsonb_array_elements(a->'between_rules') b), '-') || ' = ' || (a->>'between_rules_minor')
    from pg_temp.answer(p_ws, p_year) a $$;

-- ── what falls between ───────────────────────────────────────────────────
select pg_temp.invoice(121, 3001, '2026-01-05 10:00+01', '[[3000, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}], [1000, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(121, 3001, '[["2026-01-10 10:00+01", 4000]]');
select is(pg_temp.between(121), 'F3001 3000 = 3000', 'goods delivered in December and invoiced in January are named, the service beside them is not');
select is(pg_temp.sums(121, 2025) || ' | ' || pg_temp.sums(121), '0 0 0 open | 1000 0 1000 open 0 0', 'their amount is in neither year; the service counts when it is paid');
select pg_temp.invoice(121, 3002, '2026-01-06 10:00+01', '[[500, {"supply": "goods", "tax_facts": {"tax_point": "2024-11-30"}}], [200, {"supply": "goods", "tax_facts": {"tax_point": "2026-01-02"}}]]');
select is(pg_temp.between(121), 'F3001 3000, F3002 500 = 3500', 'of two deliveries only the one before the year, however long ago');
select pg_temp.invoice(121, 3003, '2025-12-30 10:00+01', '[[70, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-28"}}]]');
select pg_temp.invoice(121, 3004, '2026-02-01 10:00+01', '[[80, {"supply": "goods", "tax_facts": {"tax_point": "2026-01-30"}}]]');
select pg_temp.invoice(121, 3005, '2026-02-02 10:00+01', '[[90, {"supply": "goods"}]]');
select is(pg_temp.between(121), 'F3001 3000, F3002 500 = 3500', 'not goods invoiced before the turn, nor goods delivered after it');
select pg_temp.invoice(121, 3006, '2026-01-20 10:00+01', '[[-3000, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}]]', p_credits => 3001);
select is(pg_temp.between(121), 'F3001 3000, F3002 500 = 3500', 'a credit note counts on its own day by both rules');
select pg_temp.invoice(121, 3007, '2026-01-21 10:00+01', '[[600, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}]]', p_currency => 'USD');
select is(pg_temp.between(121), 'F3001 3000, F3002 500 = 3500', 'another currency is not in the sum');
select pg_temp.invoice(121, 3008, '2027-01-04 10:00+01', '[[40, {"supply": "goods", "tax_facts": {"tax_point": "2026-12-28"}}]]');
select is(pg_temp.between(121, 2027), '- = 0', 'a later turn of the year has one rule on both sides, so nothing falls between');
select pg_temp.invoice(124, 3101, '2026-01-20 10:00+01', '[[900, {"supply": "goods", "tax_facts": {"free_of_vat": {"day": "2025-12-15"}}}, "K"], [800, {"supply": "goods", "tax_facts": {"free_of_vat": {"day": "2026-01-15"}}}, "K"]]', 'invoice');
select is(pg_temp.between(124), 'F3101 900 = 900', 'goods sold inside the Union have their own day, also where the invoice is due when it is issued');

-- ── money that came in before the invoice ────────────────────────────────
select pg_temp.invoice(125, 3401, '2026-01-05 10:00+01', '[[3000, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}], [500, {"supply": "goods", "tax_facts": {"tax_point": "2026-01-04"}}], [1000, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(125, 3401, '[["2025-12-28 10:00+01", 1500], ["2026-01-08 10:00+01", 3000]]');
select is(pg_temp.between(125), 'F3401 3333 = 3333', 'an invoice stands once, with its goods of December and the third of the service that was paid in December');
select is(pg_temp.sums(125, 2025) || ' | ' || pg_temp.sums(125), '0 0 0 open | 1167 500 667 open 0 0', 'the year has the rest');
select is((pg_temp.answer(125)->>'turnover_minor')::int + (pg_temp.answer(125)->>'between_rules_minor')::int, 4500, 'what counts and what is named come to the net of the invoice');
select pg_temp.invoice(125, 3402, '2026-01-06 10:00+01', '[[600, {"supply": "general", "sells": "service"}]]', 'invoice');
select pg_temp.paid(125, 3402, '[["2025-12-28 10:00+01", 600]]');
select is(pg_temp.between(125) || ' | ' || pg_temp.sums(125), 'F3401 3333 = 3333 | 1767 500 1267 open 0 0', 'an invoice that is due when it is issued loses nothing');
select pg_temp.invoice(125, 3403, '2026-01-07 10:00+01', '[[700, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(125, 3403, '[["2025-12-30 10:00+01", 0]]', 700);
select is(pg_temp.between(125) || ' | ' || pg_temp.sums(125), 'F3401 3333, F3403 700 = 4033 | 1767 500 1267 open 0 0', 'money without a day that was confirmed before the year came in before it');
select pg_temp.invoice(125, 3404, '2027-01-02 10:00+01', '[[800, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(125, 3404, '[["2026-12-20 10:00+01", 800]]');
select is(pg_temp.between(125, 2027) || ' | ' || pg_temp.sums(125), '- = 0 | 2567 500 2067 open 0 0', 'without a turn the money counts in the year it came in');
select pg_temp.invoice(126, 3501, '2025-01-05 10:00+01', '[[600, {"supply": "goods"}], [400, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(126, 3501, '[["2024-12-20 10:00+01", 400], ["2025-01-10 10:00+01", 600]]');
select is(pg_temp.between(126, 2025) || ' | ' || pg_temp.sums(126, 2025), 'F3501 400 = 400 | 600 360 240 open 0 0', 'where a rule turns to the day of payment, the money of before is named');
select is(pg_temp.between(126) || ' | ' || pg_temp.sums(126, 2024), '- = 0 | 0 0 0 open', 'in that year alone');

-- ── whether the rule is confirmed ────────────────────────────────────────
select is(pg_temp.answer(121)->'counts_on_confirmed', 'false'::jsonb, 'the rule of France is not confirmed');
select is(pg_temp.answer(122)->'counts_on_confirmed', 'true'::jsonb, 'the rule of Germany is');
select pg_temp.invoice(122, 3201, '2026-01-05 10:00+01', '[[3000, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}]]');
select is(pg_temp.between(122), '- = 0', 'where the money counts, no delivery falls between');

-- ── where the day of issue counts ────────────────────────────────────────
select pg_temp.invoice(123, 3301, '2026-01-05 10:00+01', '[[3000, {"supply": "goods", "tax_facts": {"tax_point": "2025-12-20"}}]]');
create temporary table before_the_rule as select pg_temp.answer(123)::text as graz;
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.answer(123)) k), 'currency,goods_minor,limits,not_counted,services_minor,till_goods_minor,till_minor,till_services_minor,turnover_minor,unsaid_minor,version,year',
  'a country without a rule has the answer it had');
select is((select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.answer(121, 2025)) k), (select string_agg(k, ',' order by k) from jsonb_object_keys(pg_temp.answer(123)) k),
  'and so has a year before the rule');

-- ── the reference data alone says where a rule turns ─────────────────────
set local session_replication_role = replica;
insert into public.tax_reference(domain, country, key, valid_from, value, source, confirmed)
select 'tax_point', 'AT', 'small_business', '2025-03-01', value, 'test', true from public.tax_reference where domain = 'tax_point' and country = 'FR' and key = 'small_business';
set local session_replication_role = origin;
select pg_temp.invoice(123, 3302, '2025-01-05 10:00+01', '[[700, {"supply": "goods", "tax_facts": {"tax_point": "2024-12-20"}}]]');
select is(pg_temp.between(123, 2025) || ' | ' || pg_temp.between(123), 'F3302 700 = 700 | - = 0', 'another country with another year: that turn, and only that one');
select is(pg_temp.answer(123, 2025)->'counts_on_confirmed', 'true'::jsonb, 'with the word of its own row');
select isnt(pg_temp.answer(123)::text, (select graz from before_the_rule), 'the row alone changed the answer');

select * from finish();
rollback;
