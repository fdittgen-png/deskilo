-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The day an invoice counts on for the limit for small businesses. Bonn (Germany) counts by the money that came in, on the days of the VAT
-- return on receipts; Linz (Austria) and Bern (no row at all) by the day of issue, with the answer of before. Hamburg keeps its clock in Auckland.
begin;
select plan(34);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@paidlimit.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags,invoice_legal)
select pg_temp.u(n), name, country, cur, tz, pg_temp.u(1), 'prod', 'exempt', '{"moneyTab":true,"services":true,"invoicing":true,"counterReceipts":true}', legal::jsonb
  from (values (101,'Bonn','DE','EUR','Europe/Berlin','{"vat_tax_point": "cash", "vat_exigibility": "payment"}'), (102,'Hamburg','DE','EUR','Pacific/Auckland','{}'), (103,'Linz','AT','EUR','Europe/Vienna','{}'),
               (104,'Bern','CH','CHF','Europe/Zurich','{}'), (105,'Ulm','DE','EUR','Europe/Berlin','{}'), (106,'Celle','DE','EUR','Europe/Berlin','{}'),
               (107,'Fulda','DE','EUR','Europe/Berlin','{}'), (108,'Lille','FR','EUR','Europe/Paris','{}')) w(n, name, country, cur, tz, legal);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(101, 108) n;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- an invoice with its lines, each amount with what it says it sold; a grouping names the invoices it asks for together
create function pg_temp.invoice(p_ws int, p_id int, p_at timestamptz, p_lines jsonb, p_groups int[] default null, p_currency text default 'EUR',
                                p_snapshot jsonb default null) returns void language plpgsql as $$
begin
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                              issuer_name, signature, kind, period, issued_at, vat_totals, legal_snapshot, settles)
  select pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(100 + p_ws), pg_temp.u(100 + p_ws), 'F' || p_id, 'Sold',
         jsonb_agg(jsonb_build_object('label', 'Sold', 'amount_cents', l->0, 'vat_percent', 0) || case l->>1 when 'goods' then '{"commercial": {"supply": "goods"}}'::jsonb
                   else '{"commercial": {"supply": "general", "sells": "service"}}'::jsonb end),
         sum((l->>0)::bigint), p_currency, 'M', 'W', 'M', 's', case when p_groups is null then 'full' else 'settlement' end, null, p_at,
         jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'E', 'gross_cents', sum((l->>0)::bigint), 'net_cents', sum((l->>0)::bigint), 'vat_cents', 0)),
         p_snapshot, coalesce((select jsonb_agg(jsonb_build_object('invoice_id', i.id, 'number', i.number, 'total_cents', i.total_cents) order by o)
                      from unnest(p_groups) with ordinality g(n, o) join public.invoices i on i.id = pg_temp.u(g.n)), '[]'::jsonb)
    from jsonb_array_elements(p_lines) l;
end $$;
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
create function pg_temp.named(p_ws int, p_year int default 2026) returns text language sql as $$
  select string_agg(concat_ws(' ', n->>'number', n->>'day', n->>'currency', n->>'amount_minor', n->>'reason'), ' | ' order by i)
    from jsonb_array_elements(pg_temp.answer(p_ws, p_year)->'not_counted') with ordinality x(n, i) $$;
create function pg_temp.lim(p_ws int, p_key text, p_year int default 2026) returns text language sql as $$
  select concat_ws(' ', l->>'measured_minor', coalesce(l->>'passed_on', '-'))
    from jsonb_array_elements(pg_temp.answer(p_ws, p_year)->'limits') l where l->>'key' = 'small_business_' || p_key $$;

-- ── which day counts is data with its source ─────────────────────────────
select is((select string_agg(country || ' ' || (value->>'standard') || ' ' || confirmed, ', ' order by country collate "C") from public.tax_reference
            where domain = 'tax_point' and key = 'small_business' and country in ('AT', 'CH', 'DE') and source like '%§ 19 (2) UStG%'), 'DE receipt true', 'Germany has the row, with the section it stands on');
select is(concat_ws(' ', public.small_business_day_rule('de ', '2026-06-01'), public.small_business_day_rule('AT', '2026-06-01'), public.small_business_day_rule('CH', '2026-06-01'),
                    public.small_business_day_rule(null, '2026-06-01'), public.small_business_day_rule('DE', '2024-12-31')), 'paid issued issued issued issued',
  'the row of the country says it, from the day it holds; without one it is the day of issue');
select is(pg_temp.answer(101)->>'counts_on', 'paid', 'the answer says which day counts');

-- ── the day of the money, on the clock of the business ───────────────────
select pg_temp.invoice(101, 1001, '2025-12-31 10:00+01', '[[10000, "service"]]');
select is(pg_temp.sums(101, 2025) || ' | ' || pg_temp.sums(101), '0 0 0 open 10000 1 | 0 0 0 open 10000 1', 'invoiced and not paid is no turnover, and is said beside it');
select pg_temp.paid(101, 1001, '[["2026-01-02 10:00+01", 10000]]');
select is(pg_temp.sums(101, 2025) || ' | ' || pg_temp.sums(101), '0 0 0 open 10000 1 | 10000 0 10000 open 0 0', 'issued on 31 December and paid on 2 January it counts in January');
select pg_temp.invoice(102, 1051, '2025-12-20 10:00+13', '[[100, "service"]]');
select pg_temp.invoice(102, 1052, '2025-12-20 10:00+13', '[[2000, "goods"]]');
select pg_temp.paid(102, 1051, '[["2025-12-31 23:59+13", 100]]');
select pg_temp.paid(102, 1052, '[["2026-01-01 00:01+13", 2000]]');
select is(pg_temp.sums(102, 2025) || ' | ' || pg_temp.sums(102), '100 0 100 open 2000 1 | 2000 2000 0 open 0 0', 'the year turns on the clock of the business');

-- ── a part counts its part, the last one the rest ────────────────────────
select pg_temp.invoice(105, 1101, '2025-12-01 10:00+01', '[[3334, "goods"], [6666, "service"], [1, "service"]]');
select pg_temp.paid(105, 1101, '[["2025-12-10 10:00+01", 3333]]');
select is(pg_temp.sums(105, 2025), '3333 1111 2222 open 6668 1', 'a part paid in December counts there, goods and services in their proportion');
delete from public.invoice_matches where invoice_id = pg_temp.u(1101);
delete from public.invoice_match_payments where invoice_id = pg_temp.u(1101);
select pg_temp.paid(105, 1101, '[["2025-12-10 10:00+01", 3333], ["2026-01-10 10:00+01", 3333], ["2026-02-10 10:00+01", 3335]]');
select is(pg_temp.sums(105, 2025) || ' | ' || pg_temp.sums(105), '3333 1111 2222 open 6668 1 | 6668 2223 4445 open 0 0', 'and the parts add up to the invoice, 3334 of goods and 6667 of services');
select pg_temp.invoice(105, 1102, '2026-03-01 10:00+01', '[[500, "service"]]');
select pg_temp.paid(105, 1102, '[["2026-03-02 10:00+01", 500]]', null, 'pending');
select is(pg_temp.sums(105), '6668 2223 4445 open 500 1', 'a payment that waits for its approval has not come in');

-- ── groupings, credit notes, too much money, a write-off ─────────────────
select pg_temp.invoice(101, 1002, '2025-11-01 10:00+01', '[[1000, "service"]]');
select pg_temp.invoice(101, 1003, '2025-11-02 10:00+01', '[[700, "goods"]]');
select pg_temp.invoice(101, 1004, '2025-12-01 10:00+01', '[[1700, "service"]]', array[1002, 1003]);
select pg_temp.paid(101, 1004, '[["2025-12-15 10:00+01", 1200], ["2026-01-15 10:00+01", 500]]');
select is(pg_temp.sums(101, 2025) || ' | ' || pg_temp.sums(101), '1200 200 1000 open 10500 2 | 10500 500 10000 open 0 0',
  'a grouping pays its invoices in their order, each payment on its day, and is no sale itself');
select pg_temp.invoice(101, 1005, '2026-02-01 10:00+01', '[[-600, "service"]]');
select is(pg_temp.sums(101), '10500 500 10000 open -600 1', 'a credit note not yet given back is open too');
select pg_temp.paid(101, 1005, '[["2026-02-20 10:00+01", 0]]', 600);
set local session_replication_role = replica;
insert into public.credit_note_refunds(company_id, workspace_id, invoice_id, member_id, amount_cents, paid_at, way, status)
select i.company_id, i.workspace_id, i.id, pg_temp.u(201), r.cents, r.at::timestamptz, r.way, 'confirmed'
  from public.invoices i cross join (values (200, '2026-02-10 10:00+01', 'transfer'), (400, '2026-02-20 10:00+01', 'credit')) r(cents, at, way) where i.id = pg_temp.u(1005);
set local session_replication_role = origin;
select is(pg_temp.sums(101), '9900 500 9400 open 0 0', 'it counts when the money goes back or is kept for the customer');
select is((select string_agg(concat_ws(' ', s.day, s.services), ' | ' order by s.sold_at) from public.small_business_sold_when_paid(pg_temp.u(101), 2026) s where s.number = 'F1005'),
  '2026-02-10 -200 | 2026-02-20 -400', 'each part on its day');
select pg_temp.invoice(101, 1006, '2026-03-01 10:00+01', '[[1000, "service"]]');
select pg_temp.paid(101, 1006, '[["2026-03-05 10:00+01", 800], ["2026-03-06 10:00+01", 900]]');
select is(pg_temp.sums(101), '10900 500 10400 open 0 0', 'money above the total does not count');
select pg_temp.invoice(101, 1007, '2026-04-01 10:00+02', '[[1000, "service"]]');
select pg_temp.paid(101, 1007, '[["2026-04-05 10:00+02", 300]]', null, 'confirmed', true);
select is(pg_temp.sums(101), '11200 500 10700 open 0 0', 'what was given up is no money, and is not waited for');
select pg_temp.invoice(101, 1008, '2026-04-02 10:00+02', '[[400, "service"]]');
select pg_temp.invoice(101, 1009, '2026-04-03 10:00+02', '[[400, "service"]]', array[1008]);
select pg_temp.paid(101, 1009, '[["2026-04-05 10:00+02", 0]]', 0, 'confirmed', true);
select is(pg_temp.sums(101), '11200 500 10700 open 0 0', 'nor is a grouping given up');
select pg_temp.invoice(101, 1010, '2026-05-01 10:00+02', '[[500, "service"], [-500, "service"]]');
select is(pg_temp.sums(101), '11200 500 10700 open 0 0', 'an invoice with nothing to pay waits for nothing');

-- ── the VAT return on receipts gives the same days and amounts ───────────
create function pg_temp.disagree(p_ws int) returns bigint language sql as $$
  with ours as (
    select s.number, s.day, sum(s.goods + s.services) as net from generate_series(2025, 2026) y cross join lateral public.small_business_sold_when_paid(pg_temp.u(p_ws), y) s
     where s.state = 'sold' and s.kind = 'invoice' and s.counted group by 1, 2 having sum(s.goods + s.services) <> 0
  ), theirs as (
    select i.number, r.tax_point as day, sum(r.net_cents) as net from public.vat_return_parts(pg_temp.u(p_ws), '2025-01-01', '2026-12-31') r join public.invoices i on i.id = r.invoice_id
     group by 1, 2 having sum(r.net_cents) <> 0
  )
  select count(*) from ((table ours except table theirs) union all (table theirs except table ours)) x $$;
select ok((select count(*) from public.vat_return_parts(pg_temp.u(101), '2025-01-01', '2026-12-31')) >= 9, 'the return has these payments');
select is(pg_temp.disagree(101), 0::bigint, 'the return on receipts gives each of them the same day and the same net amount');

-- ── money without a day ──────────────────────────────────────────────────
select pg_temp.invoice(106, 1201, '2025-12-20 10:00+01', '[[1000, "service"]]');
select pg_temp.paid(106, 1201, '[["2025-12-28 10:00+01", 300], ["2026-01-05 10:00+01", 200]]', 900);
select is(pg_temp.sums(106, 2025) || ' | ' || pg_temp.sums(106), '300 0 300 open 300 1 | 200 0 200 open 100 1', 'what is confirmed without a payment behind it is neither counted nor called open');
select is(pg_temp.named(106, 2025) || ' | ' || pg_temp.named(106), 'F1201 2025-12-20 EUR 400 payment_day | F1201 2025-12-20 EUR 400 payment_day', 'it is named in each year it can belong to');
select pg_temp.invoice(106, 1202, '2026-02-01 10:00+01', '[[900, "service"]]', null, 'CHF');
select pg_temp.paid(106, 1202, '[["2026-02-05 10:00+01", 300]]');
select is(pg_temp.named(106), 'F1201 2025-12-20 EUR 400 payment_day | F1202 2026-02-01 CHF 600 currency | F1202 2026-02-05 CHF 300 currency', 'another currency is named, paid or not');
select is(pg_temp.sums(106), '200 0 200 open 100 1', 'and changes no sum');

-- ── the limit follows the money ──────────────────────────────────────────
select pg_temp.invoice(107, 1301, '2026-02-01 10:00+01', '[[2000000, "service"]]');
select pg_temp.invoice(107, 1302, '2026-03-01 10:00+01', '[[600000, "service"]]');
select is(pg_temp.lim(107, 'next_year'), '0 -', 'a limit passed by what was invoiced is not passed before the money is there');
select pg_temp.paid(107, 1301, '[["2026-02-10 10:00+01", 2000000]]');
select pg_temp.paid(107, 1302, '[["2026-07-03 10:00+02", 600000]]');
select is(pg_temp.lim(107, 'next_year') || ' | ' || pg_temp.lim(107, 'immediate'), '2600000 2026-07-03 | 2600000 -', 'it is passed on the day of the payment that passes it');
-- paid at the till: the receipt of the payment is no sale
insert into public.counter_receipts(id, workspace_id, state, kind, currency, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
select pg_temp.u(1400 + n), pg_temp.u(107), 'finalized', kind, 'EUR', 'R' || n, '{}', cents, 0, (select o.id from public.counter_country_operations o order by o.id limit 1), '2026-07-03 10:00+02'
  from (values (1, 'payment', 600000), (2, 'sale', 50)) r(n, kind, cents);
insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
select pg_temp.u(107), pg_temp.u(1400 + n), 1, 1, '{"vat_percent": 0, "commercial": {"supply": "goods"}}', cents, 0, cents from (values (1, 600000), (2, 50)) r(n, cents);
select is(pg_temp.sums(107) || ' till ' || (pg_temp.answer(107)->>'till_minor'), '2600050 50 2600000 open 0 0 till 50', 'an invoice paid at the till counts once, and a sale at the till as before');
select is((select string_agg(k, ' ' order by k collate "C") from jsonb_object_keys(pg_temp.answer(107)) k),
  'between_rules between_rules_minor counts_on counts_on_confirmed currency goods_minor limits not_counted services_minor till_goods_minor till_minor till_services_minor turnover_minor unpaid_count unpaid_minor unsaid_minor version year',
  'every key of before is there, with six beside them');

-- ── a country without the row: the answer of before ──────────────────────
-- both functions as they stood before the day of payment
CREATE OR REPLACE FUNCTION pg_temp.sold_before(p_workspace_id uuid, p_year integer)
 RETURNS TABLE(sold_at timestamp with time zone, day date, kind text, number text, currency text, counted boolean, goods bigint, services bigint, unsaid bigint, unread bigint, foreign_minor bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with ws as (
    select w.id, coalesce(nullif(w.timezone, ''), 'UTC') as tz, upper(w.currency_code) as currency,
           make_date(p_year, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as since,
           make_date(p_year + 1, 1, 1)::timestamp at time zone coalesce(nullif(w.timezone, ''), 'UTC') as until
      from public.workspaces w where w.id = p_workspace_id
  )
  select i.issued_at, (i.issued_at at time zone ws.tz)::date, 'invoice', i.number, upper(coalesce(i.currency, ws.currency)), c.counted,
         g.goods, n.net - g.goods, case when l.any_unsaid then n.net - g.goods - l.said else 0 end, 0::bigint, i.total_cents::bigint
    from ws
    join public.invoices i on i.workspace_id = ws.id and i.voided_at is null and i.kind <> 'settlement'
     and i.issued_at >= ws.since and i.issued_at < ws.until
    cross join lateral (select upper(coalesce(i.currency, ws.currency)) = ws.currency as counted) c
    -- an invoice without its tax totals counts its charges, as the app did; a credit note without them what it gives back
    cross join lateral (select coalesce(public.kpi_invoice_net(i.vat_totals), case when i.total_cents < 0 then i.total_cents
             else (select coalesce(sum((e ->> 'amount_cents')::numeric::bigint) filter (where (e ->> 'amount_cents')::numeric > 0), 0)
                     from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) end)::bigint as net) n
    cross join lateral (
      select coalesce(sum(x.net) filter (where x.sold = 'goods'), 0)::bigint as goods, coalesce(sum(x.net) filter (where x.sold = 'service'), 0)::bigint as said,
             coalesce(bool_and(x.sold = 'goods'), false) as all_goods, coalesce(bool_or(coalesce(x.sold, 'general') not in ('goods', 'service')), true) as any_unsaid
        from (select coalesce(public.sold_line_kind(e), 'general') as sold, public.invoice_line_net_cents(e) as net
                from jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) e) x) l
    -- the total of the invoice stands: where every line is goods, a cent of rounding does not become a service
    cross join lateral (select case when l.all_goods then n.net else l.goods end as goods) g
  union all
  select t.sold_at, (t.sold_at at time zone ws.tz)::date, t.kind, t.number, t.currency, t.currency = ws.currency,
         t.goods, t.services, 0::bigint, t.unsaid, t.total_minor
    from ws
    cross join lateral public.till_sold(ws.id, ws.since, ws.until) t;
$function$;
CREATE OR REPLACE FUNCTION pg_temp.answer_before(p_workspace_id uuid, p_year integer)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'pg_temp'
AS $function$
  with ws as (
    select w.id, upper(w.currency_code) as currency, upper(btrim(coalesce(w.country_code, ''))) as country,
           -- the limits of a year are those in force at its end, and of the running year those of today
           least(make_date(p_year, 12, 31), (public.business_now(p_workspace_id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as on_day
      from public.workspaces w where w.id = p_workspace_id
  ), sold as materialized (
    select s.*, row_number() over (order by s.sold_at, s.kind collate "C", s.number collate "C") as n from pg_temp.sold_before(p_workspace_id, p_year) s
  ), run as materialized (
    select s.day, sum(s.goods + s.services) over w as everything, sum(s.services) over w as services, bool_or(s.goods > 0) over w as with_goods,
           sum(case when s.kind = 'invoice' then s.goods + s.services else 0 end) over w as inv_everything,
           sum(case when s.kind = 'invoice' then s.services else 0 end) over w as inv_services,
           bool_or(s.kind = 'invoice' and s.goods > 0) over w as inv_with_goods
      from sold s where s.counted window w as (order by s.n)
  ), rows_of as (
    select t.key, t.value ->> 'effect' as effect, (t.value ->> 'cents')::bigint as cents, t.source, t.confirmed
      from ws join public.tax_reference t on t.domain = 'threshold' and t.country = ws.country and t.valid_from <= ws.on_day
       and (t.valid_to is null or t.valid_to > ws.on_day)
     where t.value ->> 'currency' = ws.currency and t.value ->> 'effect' in ('next_year', 'immediate', 'goods_next_year', 'goods_immediate')
  ), sums as (
    select coalesce(sum(s.goods), 0)::bigint as goods, coalesce(sum(s.services), 0)::bigint as services, coalesce(sum(s.unsaid), 0)::bigint as unsaid,
           coalesce(sum(s.goods) filter (where s.kind <> 'invoice'), 0)::bigint as till_goods,
           coalesce(sum(s.services) filter (where s.kind <> 'invoice'), 0)::bigint as till_services,
           coalesce(bool_or(s.goods > 0), false) as with_goods
      from sold s where s.counted
  ), limits as (
    select r.*, r.effect like 'goods\_%' as for_goods,
           case when r.effect like 'goods\_%' then 'everything' when exists (select 1 from rows_of g where g.effect like 'goods\_%') then 'services' else 'everything' end as measures
      from rows_of r
  )
  select jsonb_build_object(
    'version', 1, 'year', p_year, 'currency', ws.currency,
    'turnover_minor', sums.goods + sums.services, 'goods_minor', sums.goods, 'services_minor', sums.services,
    'till_minor', sums.till_goods + sums.till_services, 'till_goods_minor', sums.till_goods, 'till_services_minor', sums.till_services,
    -- the part of the services whose invoices do not say what they were for
    'unsaid_minor', sums.unsaid,
    'limits', (select coalesce(jsonb_agg(jsonb_build_object(
                 'key', l.key, 'effect', replace(l.effect, 'goods_', ''), 'measures', l.measures, 'for_goods', l.for_goods,
                 'limit_minor', l.cents, 'measured_minor', case l.measures when 'services' then sums.services else sums.goods + sums.services end,
                 'till_minor', case l.measures when 'services' then sums.till_services else sums.till_goods + sums.till_services end,
                 'passed_on', p.passed_on, 'passed_on_invoices', p.passed_on_invoices,
                 'till_told', exists (select 1 from public.small_business_till_told d where d.workspace_id = ws.id and d.year = p_year and d.limit_key = l.key),
                 'source', l.source, 'confirmed', l.confirmed) order by l.cents desc, l.key collate "C"), '[]'::jsonb)
                from limits l
                cross join lateral (
                  select min(r.day) filter (where case l.measures when 'services' then r.services else r.everything end > l.cents and (r.with_goods or not l.for_goods)) as passed_on,
                         min(r.day) filter (where case l.measures when 'services' then r.inv_services else r.inv_everything end > l.cents
                                                  and (r.inv_with_goods or not l.for_goods)) as passed_on_invoices
                    from run r) p
               where sums.with_goods or not l.for_goods),
    'not_counted', (select coalesce(jsonb_agg(jsonb_build_object('kind', s.kind, 'number', s.number, 'day', s.day, 'currency', s.currency,
                              'amount_minor', case when s.counted then s.unread else s.foreign_minor end,
                              'reason', case when s.counted then 'kind' else 'currency' end) order by s.n), '[]'::jsonb)
                      from sold s where not s.counted or s.unread <> 0))
    from ws cross join sums;
$function$;
set local session_replication_role = replica;
insert into public.tax_reference(domain, country, key, valid_from, value, source, confirmed)
select 'threshold', c, 'small_business_' || e, '2020-01-01', jsonb_build_object('cents', n, 'effect', e, 'currency', cur), 'test', true
  from (values ('AT', 'EUR'), ('CH', 'CHF')) x(c, cur) cross join (values ('next_year', 3000), ('goods_immediate', 5000)) y(e, n);
set local session_replication_role = origin;
create function pg_temp.trade(p_ws int, p_first int, p_currency text) returns void language plpgsql as $$
begin
  perform pg_temp.invoice(p_ws, p_first, '2025-12-31 10:00+01', '[[2000, "service"], [1500, "goods"]]', null, p_currency);
  perform pg_temp.invoice(p_ws, p_first + 1, '2026-01-31 10:00+01', '[[4001, "service"]]', null, p_currency);
  perform pg_temp.invoice(p_ws, p_first + 2, '2026-02-01 10:00+01', '[[-900, "service"]]', null, p_currency);
  perform pg_temp.invoice(p_ws, p_first + 3, '2026-03-01 10:00+01', '[[333, "goods"], [667, "service"]]', null, 'USD');
  perform pg_temp.invoice(p_ws, p_first + 4, '2026-03-02 10:00+01', '[[7000, "goods"]]', null, p_currency);
  perform pg_temp.paid(p_ws, p_first, '[["2026-01-05 10:00+01", 3500]]');
  perform pg_temp.paid(p_ws, p_first + 1, '[["2026-02-05 10:00+01", 1000]]');
end $$;
select pg_temp.trade(103, 1501, 'EUR');
select pg_temp.trade(104, 1601, 'CHF');
select is((select string_agg(concat_ws(' ', a->>'turnover_minor', jsonb_array_length(a->'limits'), jsonb_array_length(a->'not_counted')), ' | ' order by w, y)
             from (values (103), (104)) x(w) cross join (values (2025), (2026)) z(y) cross join lateral pg_temp.answer(w, y) a), '3500 2 0 | 10101 2 1 | 3500 2 0 | 10101 2 1',
  'Austria and Switzerland count by the day of issue');
select is((select count(*) from (values (103), (104)) x(w) cross join (values (2025), (2026)) z(y)
            where pg_temp.answer(w, y)::text is distinct from pg_temp.answer_before(pg_temp.u(w), y)::text), 0::bigint, 'with the answer of before, to the byte');
select ok(not (pg_temp.answer(103) ? 'counts_on'), 'and nothing beside it');

-- ── France: the rule holds from 1 July 2026, so for the year 2026, and the year before keeps its own ──
select pg_temp.invoice(108, 1701, '2025-12-20 10:00+01', '[[3500, "service"]]');
select pg_temp.paid(108, 1701, '[["2026-01-05 10:00+01", 3500]]');
select pg_temp.invoice(108, 1702, '2025-11-01 10:00+01', '[[700, "goods"]]', null, 'EUR', '{"seller_country": "FR", "vat_exigibility": "payment", "vat_exigibility_goods": "delivery"}');
select is(pg_temp.answer(108, 2025)->>'turnover_minor', '4200', '2025 counts by the day of issue');
select is(pg_temp.answer(108, 2025)::text, pg_temp.answer_before(pg_temp.u(108), 2025)::text, 'with the answer of before, to the byte');
select is((pg_temp.answer(108)->>'counts_on') || ' ' || pg_temp.sums(108), 'tax_due 3500 0 3500 open 0 0', 'issued in December 2025 and paid in January 2026, the service stands in both years');

-- ── nobody but the server reads the parts ────────────────────────────────
select is((select count(*) from unnest(array['public.small_business_day_rule(text, date)', 'public.small_business_split(jsonb, jsonb, bigint)', 'public.invoice_money_in(uuid)',
                                             'public.small_business_sold_when_paid(uuid, integer, text)', 'public.small_business_sold(uuid, integer)']) f
             cross join unnest(array['anon', 'authenticated']) r where has_function_privilege(r, f, 'execute')), 0::bigint, 'the helpers are closed to apps');

select * from finish();
rollback;
