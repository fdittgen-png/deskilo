-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The day an invoice counts on for the limit for small businesses in France: the day its VAT would fall due. Lyon waits for the money of its
-- services, Nice chose invoices, Brest has money whose day nobody recorded. The days are those of the VAT return.
begin;
select plan(15);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@paidlimit.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags,invoice_legal)
select pg_temp.u(n), name, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'prod', 'exempt', '{"moneyTab":true,"services":true,"invoicing":true}', legal::jsonb
  from (values (111, 'Lyon', '{}'), (112, 'Nice', '{"vat_tax_point": "invoice", "vat_exigibility": "invoice"}'), (113, 'Brest', '{}')) w(n, name, legal);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(111, 113) n;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- an invoice: each line is [cents, commercial facts]; [p_says] is what it states of its VAT, 'payment' with goods at their delivery;
-- without it the invoice takes what the business chose
create function pg_temp.invoice(p_ws int, p_id int, p_at timestamptz, p_lines jsonb, p_says text default null) returns void language sql as $$
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                              issuer_name, signature, kind, period, issued_at, vat_totals, legal_snapshot, settles)
  select pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(100 + p_ws), pg_temp.u(100 + p_ws), 'F' || p_id, 'Sold',
         jsonb_agg(jsonb_build_object('label', 'Sold', 'amount_cents', l->0, 'vat_percent', 0, 'commercial', l->1)), sum((l->>0)::bigint), 'EUR', 'M', 'W', 'M', 's', 'full', null, p_at,
         jsonb_build_array(jsonb_build_object('percent', 0, 'category', 'E', 'gross_cents', sum((l->>0)::bigint), 'net_cents', sum((l->>0)::bigint), 'vat_cents', 0)),
         case when p_says is not null then jsonb_build_object('seller_country', 'FR', 'vat_exigibility', p_says)
           || case p_says when 'payment' then '{"vat_exigibility_goods": "delivery"}'::jsonb else '{}'::jsonb end end, '[]'::jsonb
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
create function pg_temp.answer(p_ws int, p_year int default 2027) returns jsonb language sql as $$
  select public.small_business_turnover_v1(pg_temp.u(p_ws), p_year) $$;
-- the sums of a year: everything, goods, services, and what is open
create function pg_temp.sums(p_ws int, p_year int default 2027) returns text language sql as $$
  select concat_ws(' ', a->>'turnover_minor', a->>'goods_minor', a->>'services_minor', 'open', a->>'unpaid_minor', a->>'unpaid_count') from pg_temp.answer(p_ws, p_year) a $$;
create function pg_temp.disagree(p_ws int) returns bigint language sql as $$
  with ours as (
    select s.number, s.day, sum(s.goods + s.services) as net from generate_series(2026, 2027) y
     cross join lateral public.small_business_sold_when_paid(pg_temp.u(p_ws), y, 'tax_due') s where s.state = 'sold' and s.counted group by 1, 2 having sum(s.goods + s.services) <> 0
  ), theirs as (
    select i.number, r.tax_point as day, sum(r.net_cents) as net from public.vat_return_parts(pg_temp.u(p_ws), '2026-01-01', '2027-12-31') r join public.invoices i on i.id = r.invoice_id
     group by 1, 2 having sum(r.net_cents) <> 0
  )
  select count(*) from ((table ours except table theirs) union all (table theirs except table ours)) x $$;

select is(concat_ws(' ', public.small_business_day_rule('FR', '2026-07-01'), public.small_business_day_rule('DE', '2026-07-01'), public.small_business_day_rule('AT', '2026-07-01'),
                    public.small_business_day_rule('FR', '2026-06-30')), 'tax_due paid issued issued', 'France counts by the day the VAT falls due, from the day its row holds');
select is((select confirmed from public.tax_reference where domain = 'tax_point' and country = 'FR' and key = 'small_business'), false, 'nobody of the trade has confirmed it');
select is(pg_temp.answer(111)->>'counts_on', 'tax_due', 'the answer says which day counts');

-- ── a service, and what an invoice says of its own day ───────────────────
select pg_temp.invoice(111, 2001, '2026-12-01 10:00+01', '[[10000, {"supply": "general", "sells": "service"}]]', 'payment');
select pg_temp.paid(111, 2001, '[["2026-12-31 23:30+01", 4000], ["2027-01-02 10:00+01", 6000]]');
select is(pg_temp.sums(111, 2026) || ' | ' || pg_temp.sums(111), '4000 0 4000 open 6000 1 | 6000 0 6000 open 0 0', 'a service counts when it is paid, each part on its day');
select pg_temp.invoice(111, 2004, '2026-12-31 10:00+01', '[[600, {"supply": "general", "sells": "service"}]]', 'invoice');
select is(pg_temp.sums(111, 2026), '4600 0 4600 open 6000 1', 'an invoice that says its VAT is due when it is issued counts there, and is not waited for');

-- ── goods ────────────────────────────────────────────────────────────────
select pg_temp.invoice(111, 2002, '2027-01-05 10:00+01', '[[3000, {"supply": "goods", "tax_facts": {"tax_point": "2026-12-20"}}], [1000, {"supply": "general", "sells": "service"}]]', 'payment');
select pg_temp.paid(111, 2002, '[["2027-01-10 10:00+01", 2000]]');
select pg_temp.invoice(111, 2003, '2027-01-06 10:00+01', '[[800, {"supply": "goods"}]]', 'payment');
select is(pg_temp.sums(111, 2026), '7600 3000 4600 open 6000 1', 'goods count on the day of their delivery, though their invoice is of the next year');
select is(pg_temp.sums(111), '7300 800 6500 open 500 1', 'half of the money pays half of the service beside them; goods without a day count when they are invoiced');
select is(pg_temp.disagree(111), 0::bigint, 'the VAT return has the same days and amounts');

-- ── a business that chose invoices ───────────────────────────────────────
select pg_temp.invoice(112, 2101, '2026-12-31 10:00+01', '[[10000, {"supply": "general", "sells": "service"}]]');
select pg_temp.paid(112, 2101, '[["2027-01-02 10:00+01", 10000]]');
select pg_temp.invoice(112, 2103, '2026-12-30 10:00+01', '[[-500, {"supply": "general", "sells": "service"}]]', 'nothing');
select is(pg_temp.sums(112, 2026) || ' | ' || pg_temp.sums(112), '9500 0 9500 open 0 0 | 0 0 0 open 0 0', 'its services count when they are invoiced, its credit notes too');
select pg_temp.invoice(112, 2102, '2026-12-31 11:00+01', '[[700, {"supply": "general", "sells": "service"}]]', 'payment');
select pg_temp.paid(112, 2102, '[["2027-01-02 10:00+01", 700]]');
select pg_temp.invoice(112, 2104, '2026-12-29 10:00+01', '[[300, {"supply": "general", "sells": "service", "deposit": {"role": "asked", "for": "service"}}]]');
select pg_temp.paid(112, 2104, '[["2027-01-03 10:00+01", 300]]');
select is(pg_temp.sums(112, 2026) || ' | ' || pg_temp.sums(112), '9800 0 9800 open 700 1 | 700 0 700 open 0 0', 'but an invoice that says payment waits for the money');
select is(pg_temp.disagree(112), 0::bigint, 'the VAT return has the same days and amounts');
-- were the VAT of a deposit due with its money alone, as other countries have it
set local session_replication_role = replica;
insert into public.tax_reference(domain, country, key, valid_from, value, source, confirmed) values ('issuing_gate', 'FR', 'quote_deposit_vat_on_receipt', '1900-01-01', '{"supported": true, "requires_tax_number": false, "national_channel_required": false}', 'test', true);
set local session_replication_role = origin;
select is(pg_temp.sums(112, 2026) || ' | ' || pg_temp.sums(112) || ' | ' || pg_temp.disagree(112), '9500 0 9500 open 1000 2 | 1000 0 1000 open 0 0 | 0', 'the deposit waits for the money here and in the return');

-- ── money without a day ──────────────────────────────────────────────────
select pg_temp.invoice(113, 2201, '2027-02-01 10:00+01', '[[1000, {"supply": "goods"}], [1000, {"supply": "general", "sells": "service"}]]', 'payment');
select pg_temp.paid(113, 2201, '[["2027-02-05 10:00+01", 400]]', 1000);
select is(pg_temp.sums(113), '1200 1000 200 open 500 1', 'the goods stand by themselves, the service has what the money pays of it');
select is((select string_agg(concat_ws(' ', n->>'number', n->>'amount_minor', n->>'reason'), ' | ') from jsonb_array_elements(pg_temp.answer(113)->'not_counted') n),
  'F2201 300 payment_day', 'and only its part of the money without a day is named');
select is((select count(*) from unnest(array['anon', 'authenticated']) r where has_function_privilege(r, 'public.invoice_goods_due_days(jsonb, jsonb, date, boolean)', 'execute')),
  0::bigint, 'the helper is closed to apps');

select * from finish();
rollback;
