-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The sales at the till in the summary of the costs. Lille sells at its till and by invoice and buys a little, Metz never had a till, Reims shows the
-- receipts that cannot be counted, Apia keeps a clock of its own, thirteen hours ahead of the server's.
begin;
select plan(21);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@tillcosts.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags)
select pg_temp.u(n), name, 'FR', 'EUR', tz, pg_temp.u(1), 'prod',
       '{"moneyTab":true,"invoicing":true,"purchases":true,"purchaseAnalytics":true,"supplyExpenses":true,"counterReceipts":true}'
  from (values (101,'Lille','Europe/Paris'),(102,'Metz','Europe/Paris'),(103,'Reims','Europe/Paris'),(104,'Apia','Pacific/Apia')) w(n, name, tz);
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status)
select pg_temp.u(100 + n), pg_temp.u(n), pg_temp.u(1), true, true, 'active' from generate_series(101, 104) n;

-- a receipt with its lines, each a net amount and its rate; its total is what the lines come to, or p_total
create function pg_temp.receipt(p_ws int, p_id int, p_kind text, p_at timestamptz, p_lines jsonb, p_corrects int default null, p_currency text default 'EUR',
                                p_total bigint default null, p_state text default 'finalized') returns void language plpgsql as $$
begin
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
  select pg_temp.u(p_id), pg_temp.u(p_ws), p_state, p_kind, p_currency, pg_temp.u(p_corrects), case when p_state = 'finalized' then 'R' || p_id end,
         case when p_state = 'finalized' then '{}'::jsonb end, coalesce(p_total, s.gross), 0,
         case when p_state = 'finalized' then (select o.id from public.counter_country_operations o order by o.id limit 1) end,
         case when p_state = 'finalized' then p_at end
    from (select coalesce(sum(round((l->>0)::numeric * (100 + (l->>1)::numeric) / 100)), 0)::bigint as gross from jsonb_array_elements(p_lines) l) s;
  insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
  select pg_temp.u(p_ws), pg_temp.u(p_id), n, 1, jsonb_build_object('vat_percent', l->1, 'commercial', jsonb_build_object('supply', 'goods')),
         (l->>0)::bigint, round((l->>0)::numeric * (l->>1)::numeric / 100)::bigint, round((l->>0)::numeric * (100 + (l->>1)::numeric) / 100)::bigint
    from jsonb_array_elements(p_lines) with ordinality x(l, n);
end $$;
-- an invoice of a month over a net amount at 20 %
create function pg_temp.invoice(p_ws int, p_id int, p_period text, p_net int) returns void language sql as $$
  insert into public.invoices(id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name,
                              issuer_name, signature, period, issued_at, vat_totals)
  values (pg_temp.u(p_id), pg_temp.u(p_ws), pg_temp.u(100 + p_ws), pg_temp.u(100 + p_ws), 'F' || p_id, 'Sold',
          jsonb_build_array(jsonb_build_object('label', 'Sold', 'amount_cents', p_net * 12 / 10, 'vat_percent', 20)), p_net * 12 / 10, 'EUR', 'M', 'W', 'M', 's',
          p_period, (p_period || '-10 10:00+00')::timestamptz,
          jsonb_build_array(jsonb_build_object('percent', 20, 'category', 'S', 'gross_cents', p_net * 12 / 10, 'net_cents', p_net, 'vat_cents', p_net / 5))) $$;
create function pg_temp.answer(p_ws int, p_from text, p_to text default null) returns jsonb language sql as $$
  select public.kpi_costs_summary(pg_temp.u(p_ws), p_from, coalesce(p_to, p_from)) $$;
-- the sales of the months, of these the till, and what is left of them after the costs
create function pg_temp.sums(p_ws int, p_from text, p_to text default null) returns text language sql as $$
  select concat_ws(' ', coalesce(a->>'net_sales_minor', '-'), 'till', case when a ? 'till_net_sales_minor' then coalesce(a->>'till_net_sales_minor', '-') else 'none' end,
                   'left', coalesce(a->>'contribution_minor', '-')) from pg_temp.answer(p_ws, p_from, p_to) a $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- ── a business without a till ────────────────────────────────────────────
select pg_temp.invoice(102, 1001, '2025-10', 2000);
select is(pg_temp.answer(102, '2025-10') - 'computed_at',
  '{"kpi": "purchases.costs", "version": 1, "from": "2025-10", "to": "2025-10", "timezone": "Europe/Paris", "currency": "EUR", "operating_costs_minor": "0",
    "unresolved_lines": 0, "unqualified_lines": 0, "acquisitions_minor": null, "net_sales_minor": "2000", "contribution_minor": "2000",
    "book_depreciation_minor": null, "after_depreciation_minor": null, "unbilled_minor": null, "unbilled_overdue_minor": null,
    "unbilled_upcoming_minor": null, "forecast_minor": null, "quality": [], "reasons": ["asset_register_off", "no_contracts"]}'::jsonb,
  'a business that never sold at a till reads the answer it always had, without the new field');
select pg_temp.receipt(102, 500, 'sale', '2025-10-05 10:00+02', '[[700, 20]]', p_state => 'draft');
select pg_temp.receipt(102, 501, 'payment', '2025-10-06 10:00+02', '[[2000, 20]]');
select is(pg_temp.sums(102, '2025-10'), '2000 till none left 2000', 'neither a draft nor the payment of an invoice makes it a business with a till');

-- ── the till beside the invoices ─────────────────────────────────────────
select pg_temp.receipt(101, 600, 'sale', '2025-10-05 10:00+02', '[[1000, 20], [2000, 5.5]]');
select is(pg_temp.sums(101, '2025-10'), '3000 till 3000 left 3000', 'a business that sells only at its till has sales: net of two rates, not the 3310 that were paid');
select pg_temp.invoice(101, 1002, '2025-10', 4000);
select is(pg_temp.sums(101, '2025-10'), '7000 till 3000 left 7000', 'its invoices count beside the till');
select pg_temp.receipt(101, 601, 'payment', '2025-10-12 10:00+02', '[[4000, 20]]');
select is(pg_temp.sums(101, '2025-10'), '7000 till 3000 left 7000', 'an invoice paid at the till counts once, as the invoice');
select is(pg_temp.sums(101, '2025-09'), '0 till 0 left 0', 'a month in which the till sold nothing says zero, which is known');

-- ── the day is the one on the clock of the business ──────────────────────
select pg_temp.receipt(101, 602, 'sale', '2025-12-31 23:59+01', '[[100, 20]]');
select pg_temp.receipt(101, 603, 'sale', '2026-01-01 00:01+01', '[[30, 20]]');
select is(pg_temp.sums(101, '2025-12') || ' | ' || pg_temp.sums(101, '2026-01'), '100 till 100 left 100 | 30 till 30 left 30',
  'a sale at 23:59 on 31 December counts in December, one at 00:01 on 1 January in January');
select is(pg_temp.sums(101, '2025-12', '2026-01'), '130 till 130 left 130', 'both months together hold both');
select pg_temp.receipt(104, 604, 'sale', '2025-12-31 23:59+13', '[[100, 20]]');
select pg_temp.receipt(104, 605, 'sale', '2026-01-01 00:01+13', '[[30, 20]]');
select is(pg_temp.sums(104, '2025-12') || ' | ' || pg_temp.sums(104, '2026-01'), '100 till 100 left 100 | 30 till 30 left 30',
  'the clock is the one of the business, not the one of the server');

-- ── a correction counts on its own day ───────────────────────────────────
select pg_temp.receipt(101, 606, 'correction', '2025-11-03 10:00+01', '[[1000, 20]]', 600);
select is(pg_temp.sums(101, '2025-10') || ' | ' || pg_temp.sums(101, '2025-11'), '7000 till 3000 left 7000 | -1000 till -1000 left -1000',
  'a correction in a later month is taken off there, and the month of the sale stays');

-- ── what a VAT return left out is a sale all the same ────────────────────
insert into public.vat_declarations(id, workspace_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count, created_by_name)
values (pg_temp.u(901), pg_temp.u(101), '2025-10-01', '2025-10-31', 'draft', '[]'::jsonb, 4000, 800, 'EUR', 1, 'M');
alter table public.vat_declarations disable trigger user;
update public.vat_declarations set status = 'filed', till_left_out = true, submitted_at = '2025-11-12 10:00+01' where id = pg_temp.u(901);
alter table public.vat_declarations enable trigger user;
select is(pg_temp.sums(101, '2025-10'), '7000 till 3000 left 7000', 'a declared month holds its sales as before');

-- ── the costs are taken off everything that was sold ─────────────────────
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values (pg_temp.u(801), pg_temp.u(101), '1', 'Supplies', 'active');
do $$ begin perform set_config('t.bill', public.save_purchase_draft_v1(pg_temp.u(101), pg_temp.u(803), 0, jsonb_build_object('kind', 'bill', 'supplier_id', pg_temp.u(801),
  'original_reference', 'F-1', 'original_date', '2025-10-10', 'due_on', '2025-11-30', 'payer_kind', 'unpaid', 'lines', jsonb_build_array(jsonb_build_object(
    'description', 'Cleaning', 'gross_cents', 500, 'net_cents', 500, 'tax_cents', 0, 'tax_rate_percent', 0, 'recoverable_tax_cents', 0,
    'nonrecoverable_tax_cents', 0, 'recognition_kind', 'operating')))) ->> 'purchase_id', true); end $$;
alter table public.purchase_documents disable trigger user;
update public.purchase_documents set state = 'approved', decided_by_member_id = pg_temp.u(201) where id = current_setting('t.bill')::uuid;
alter table public.purchase_documents enable trigger user;
select is(pg_temp.sums(101, '2025-10'), '7000 till 3000 left 6500', 'what is left is the invoices and the till less the costs');

-- ── what cannot be counted ───────────────────────────────────────────────
select pg_temp.receipt(103, 610, 'sale', '2025-10-05 10:00+02', '[[1000, 20]]');
select pg_temp.receipt(103, 611, 'sale', '2025-10-06 10:00+02', '[[500, 20]]', p_currency => 'CHF');
select pg_temp.receipt(103, 612, 'sale', '2025-11-06 10:00+01', '[]', p_total => 1200);
select pg_temp.receipt(103, 613, 'sale', '2025-12-06 10:00+01', '[[1000, 20]]', p_total => 2400);
select pg_temp.receipt(103, 614, 'sale', '2026-01-06 10:00+01', '[[1000, 20]]');
select is(pg_temp.sums(103, '2025-10'), '- till - left -', 'a receipt in another currency leaves the sales unknown, not smaller');
select is(pg_temp.answer(103, '2025-10') -> 'reasons', '["till_currency_mix", "asset_register_off", "no_contracts"]'::jsonb, 'and it says why');
select is(pg_temp.answer(103, '2025-10') ->> 'operating_costs_minor', '0', 'the costs are known all the same');
select is(pg_temp.sums(103, '2025-11'), '- till - left -', 'a receipt without its lines leaves the sales unknown, not zero');
select is(pg_temp.answer(103, '2025-11') -> 'reasons', '["till_lines_missing", "asset_register_off", "no_contracts"]'::jsonb, 'with a reason of its own');
select is(pg_temp.sums(103, '2025-12'), '- till - left -', 'nor does a receipt count whose lines do not make up its total');
select is(pg_temp.answer(103, '2025-10', '2025-11') -> 'reasons', '["till_currency_mix", "till_lines_missing", "asset_register_off", "no_contracts"]'::jsonb,
  'two reasons are both said');
select is(pg_temp.sums(103, '2026-01'), '1000 till 1000 left 1000', 'a month without such a receipt is known');

-- ── the helper is for the server alone ───────────────────────────────────
select ok(not has_function_privilege('authenticated', 'public.till_sold(uuid, timestamptz, timestamptz)', 'execute')
          and not has_function_privilege('anon', 'public.till_sold(uuid, timestamptz, timestamptz)', 'execute'), 'nobody calls the helper from outside');

select * from finish();
rollback;
