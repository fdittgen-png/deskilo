-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The till in the returns. Rennes declared October 2026 before the till stood in returns. November: goods and services at two rates in cash and
-- by card on the 14th, the service corrected on the 20th and given back on the 21st, an invoice paid at the till on the 10th, and the 28th not
-- closed. The return, the books and what the French sales report is made of come to the same cent. test/features/money/till_month_agrees_test.dart
-- reads the answer between the two marks below and makes the French report of it.
begin;
select plan(41);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@tillreturn.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags) values
 (pg_temp.u(101),'Rennes','FR','EUR','Europe/Paris',pg_temp.u(1),'prod','vat_registered','{"moneyTab":true,"vatManagement":true,"vatDeclarations":true,"services":true,"invoicing":true,"standaloneInvoicing":true,"counterReceipts":true,"counterTillSessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values
 (pg_temp.u(301),pg_temp.u(101),'Centrum','FR',true), (pg_temp.u(302),pg_temp.u(101),'Haven','FR',false);
insert into public.counter_tills(id,workspace_id,site_id,name) values
 (pg_temp.u(401),pg_temp.u(101),pg_temp.u(301),'Front'), (pg_temp.u(402),pg_temp.u(101),pg_temp.u(302),'Hill');
insert into public.book_accounts(id, workspace_id, issuer_site_id, code, name, account_type, is_posting)
select pg_temp.u(n), pg_temp.u(101), pg_temp.u(301), code, code, kind, true
  from (values (701,'1000','asset'),(702,'1361','asset'),(703,'1360','asset'),(704,'1400','asset'),(705,'8400','income'),
               (706,'8300','income'),(707,'1776','liability'),(708,'2020','expense'),(709,'4900','expense'),(710,'1600','liability'),(711,'1775','liability'),(712,'1200','asset')) a(n, code, kind);
insert into public.book_mappings(workspace_id, issuer_site_id, role, account_id, effective_from)
select pg_temp.u(101), pg_temp.u(301), role, pg_temp.u(n), '2020-01-01'
  from (values ('card_receipts',702),('clearing',703),('customers',704),('revenue',705),('revenue_goods',706),
               ('vat_output',707),('cash_difference',708),('expenses',709),('suppliers',710),('vat_pending',711),('bank',712),('cash',701)) m(role, n);

-- a session, closed or open, and the close of its day
create function pg_temp.session(p_id int, p_till int, p_close int, p_day date, p_diff bigint, p_banked bigint) returns void language plpgsql as $$
begin
  if p_close is not null then
    insert into public.counter_day_closes(id, workspace_id, site_key, business_date, number, report)
    values (pg_temp.u(p_close), pg_temp.u(101), p_close::text, p_day, 'Z' || p_close, '{}');
  end if;
  insert into public.counter_till_sessions(id, workspace_id, till_id, float_minor, day_close_id, difference_minor, banked_minor, state, closed_at, counted_minor, expected_minor)
  values (pg_temp.u(p_id), pg_temp.u(101), pg_temp.u(p_till), 0, pg_temp.u(p_close), p_diff, p_banked,
          case when p_close is null then 'open' else 'closed' end, case when p_close is not null then p_day + time '20:00' end,
          case when p_close is not null then 10000 + p_diff end, case when p_close is not null then 10000 end);
end $$;
-- a receipt with its lines (percent, net, tax, supply, category) and its tenders (kind, amount, reference of the card payment)
create function pg_temp.receipt(p_id int, p_kind text, p_at timestamptz, p_session int, p_corrects int, p_lines jsonb, p_tenders jsonb) returns void language plpgsql as $$
begin
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor,
                                      operation_id, finalized_at, till_session_id)
  select pg_temp.u(p_id), pg_temp.u(101), 'finalized', p_kind, 'EUR', pg_temp.u(p_corrects), 'R' || p_id,
         jsonb_build_object('tax_breakdown', (select jsonb_agg(jsonb_build_object('percent', l->0, 'category', coalesce(l->>4, 'S'), 'net_minor', l->1, 'tax_minor', l->2,
           'gross_minor', (l->>1)::bigint + (l->>2)::bigint)) from jsonb_array_elements(p_lines) l)),
         sum((l->>1)::bigint + (l->>2)::bigint), sum((l->>2)::bigint),
         (select o.id from public.counter_country_operations o order by o.id limit 1), p_at, pg_temp.u(p_session)
    from jsonb_array_elements(p_lines) l;
  insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
  select pg_temp.u(101), pg_temp.u(p_id), n, 1,
         jsonb_build_object('vat_percent', l->0, 'vat_category', coalesce(l->>4, 'S'), 'supply', l->>3, 'commercial', jsonb_build_object('supply', l->>3)),
         (l->>1)::bigint, (l->>2)::bigint, (l->>1)::bigint + (l->>2)::bigint
    from jsonb_array_elements(p_lines) with ordinality x(l, n);
  insert into public.counter_tenders(workspace_id, receipt_id, part, kind, amount_minor, provider_key, state, request_id)
  select pg_temp.u(101), pg_temp.u(p_id), n, t->>0, (t->>1)::bigint, t->>2, 'accepted', gen_random_uuid()
    from jsonb_array_elements(p_tenders) with ordinality x(t, n);
end $$;
-- the entries of the till between two days, one line each: date, kind, number, then role, debit or credit
create function pg_temp.books(p_from date, p_to date, p_site int default 301) returns text language sql as $$
  select string_agg(concat_ws(' ', p->>'date', p->>'kind', p->>'document_number',
           (select string_agg(concat(l->>'role', coalesce(':' || (l->>'qualifier'), ''), (l->>'debit_cents')::bigint - (l->>'credit_cents')::bigint), ' ' order by n)
              from jsonb_array_elements(p->'lines') with ordinality x(l, n))), ' | ' order by i)
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(p_site), p_from, p_to)->'postings') with ordinality q(p, i) $$;
create function pg_temp.blocks(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat(b->>'block', ':', b->>'subject'), ' ' order by b->>'subject' collate "C")
    from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), p_from, p_to)->'blockers') b $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- a moment of the system columns, or a mark only a migration sets
create function pg_temp.put(p_table text, p_id uuid, p_set text) returns void language plpgsql as $$
begin
  execute format('alter table public.%I disable trigger user', p_table);
  execute format('update public.%I set %s where id = %L', p_table, p_set, p_id);
  execute format('alter table public.%I enable trigger user', p_table);
end $$;
-- the output side of a return: day, rate, category, net and tax, the till marked, corrections of a declared return marked
create function pg_temp.told(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat_ws(' ', case when v.correction then 'late' end, case when v.invoice_id is null then 'till' else 'invoice' end, v.tax_point, v.percent, v.category,
           v.net_cents, v.gross_cents - v.net_cents), ' | ' order by v.correction, v.tax_point, v.invoice_id nulls last, v.percent desc, v.net_cents)
    from public.vat_return_lines(pg_temp.u(101), p_from, p_to) v where v.direction = 'output' $$;
create function pg_temp.declared(p_from date) returns public.vat_declarations language sql as $$
  select d from public.vat_declarations d where d.workspace_id = pg_temp.u(101) and d.period_start = p_from $$;
create function pg_temp.left_out(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat_ws(' ', sale_count, sale_minor, correction_count, correction_minor), ' | ') from public.till_sales_not_in_returns_v1(pg_temp.u(101), p_from, p_to) $$;

insert into public.setting_values(scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"');

-- October, declared while returns knew nothing of the till
select pg_temp.session(500, 401, 800, '2026-10-15', 0, 0);
select pg_temp.receipt(600, 'sale', '2026-10-15 10:00+02', 500, null, '[[20, 1000, 200, "goods"]]', '[["cash", 1200]]');
insert into public.vat_declarations(id, workspace_id, period_start, period_end, status, lines, total_net_cents, total_vat_cents, currency, invoice_count, created_by_name)
values (pg_temp.u(901), pg_temp.u(101), '2026-10-01', '2026-10-31', 'draft', '[]', 0, 0, 'EUR', 0, 'M');
select pg_temp.put('vat_declarations', pg_temp.u(901), $$status = 'filed', till_left_out = true, submitted_at = '2026-11-12 10:00+01'$$);

insert into public.invoices(id, workspace_id, site_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name,
                            signature, kind, period, issued_at, vat_totals, legal_snapshot)
values (pg_temp.u(1001), pg_temp.u(101), pg_temp.u(301), pg_temp.u(201), pg_temp.u(201), 'F-1', 'Desk', '[{"label": "Desk", "amount_cents": 12000, "vat_percent": 20}]',
        12000, 'EUR', 'M', 'Rennes', 'M', 's', 'full', '2026-11', '2026-11-10 09:00+01', '[{"percent": 20, "category": "S"}]',
        '{"seller_country": "FR", "vat_exigibility": "payment"}');
insert into public.invoice_matches(workspace_id, invoice_id, paid_cents, resolution, matched_at) values (pg_temp.u(101), pg_temp.u(1001), 12000, 'exact', '2026-11-10 10:00+01');
select pg_temp.receipt(602, 'payment', '2026-11-10 10:00+01', null, null, '[[0, 12000, 0, "service"]]', '[["cash", 12000]]');
create temp table without_till as select pg_temp.told('2026-11-01', '2026-11-30') as told;
select is((select told from without_till), 'invoice 2026-11-10 20 S 10000 2000', 'an invoice paid at the till is in the return through the invoice alone');
select ok(not exists (select 1 from jsonb_array_elements((select lines from public.vat_return_summary(pg_temp.u(101), '2026-11-01', '2026-11-30'))) l where l ? 'till_gross_cents'),
  'a line without a sale at the till says nothing of a till');

select pg_temp.session(501, 401, 801, '2026-11-14', 0, 0);
select pg_temp.receipt(611, 'sale', '2026-11-14 10:00+01', 501, null, '[[20, 5000, 1000, "goods"], [20, 3000, 600, "service"]]', '[["cash", 9600]]');
select pg_temp.receipt(612, 'sale', '2026-11-14 23:59+01', 501, null, '[[10, 2000, 200, "service"]]', '[["card", 2200]]');
select pg_temp.receipt(613, 'correction', '2026-11-20 10:00+01', null, 611, '[[20, 3000, 600, "service"]]', '[]');
insert into public.counter_refunds(id, workspace_id, receipt_id, part, kind, amount_minor, request_id) values (pg_temp.u(631), pg_temp.u(101), pg_temp.u(613), 1, 'other', 3600, gen_random_uuid());
select pg_temp.put('counter_refunds', pg_temp.u(631), $$created_datetime = '2026-11-21 10:00+01'$$);
select pg_temp.session(502, 401, null, null, null, null);
select pg_temp.receipt(614, 'sale', '2026-11-28 10:00+01', 502, null, '[[5.5, 1000, 55, "goods"]]', '[["cash", 1055]]');

select is(pg_temp.told('2026-11-01', '2026-11-30'),
  'invoice 2026-11-10 20 S 10000 2000 | till 2026-11-14 20 S 8000 1600 | till 2026-11-14 10 S 2000 200 | till 2026-11-20 20 S -3000 -600 | till 2026-11-28 5.5 S 1000 55',
  'each sale and correction on its own day, the day nobody closed among them, the money given back not');
select is((select concat_ws(' ', total_net_cents, total_vat_cents, invoice_count) from public.vat_return_summary(pg_temp.u(101), '2026-11-01', '2026-11-30')), '18000 3255 1',
  'the sums of the month, and one invoice behind them');
select is((select string_agg(concat_ws(' ', l->>'percent', l->>'till_gross_cents'), ' | ' order by (l->>'percent')::numeric desc)
             from jsonb_array_elements((select lines from public.vat_return_summary(pg_temp.u(101), '2026-11-01', '2026-11-30'))) l), '20 6000 | 10 2200 | 5.5 1055',
  'each line says how much of it was sold at the till');
create temp table said as select public.till_in_returns_v1(pg_temp.u(101), '2026-11-01', '2026-11-30') as j;
select is((select j from said),
-- MONTH
'{"currency": "EUR", "sales": 3, "sales_cents": 12855, "corrections": 1, "corrections_cents": 3600,
  "not_closed": [{"day": "2026-11-28", "till": "Front", "count": 1, "total_cents": 1055}],
  "days": [{"day": "2026-11-14", "goods": false, "percent": 20, "net_cents": 3000, "tax_cents": 600, "receipts": 1},
           {"day": "2026-11-14", "goods": true, "percent": 20, "net_cents": 5000, "tax_cents": 1000, "receipts": 1},
           {"day": "2026-11-14", "goods": false, "percent": 10, "net_cents": 2000, "tax_cents": 200, "receipts": 1},
           {"day": "2026-11-20", "goods": false, "percent": 20, "net_cents": -3000, "tax_cents": -600, "receipts": 1},
           {"day": "2026-11-28", "goods": true, "percent": 5.5, "net_cents": 1000, "tax_cents": 55, "receipts": 1}],
  "money": [{"day": "2026-11-14", "percent": 20, "gross_cents": 3600, "tax_cents": 600},
            {"day": "2026-11-14", "percent": 10, "gross_cents": 2200, "tax_cents": 200},
            {"day": "2026-11-21", "percent": 20, "gross_cents": -3600, "tax_cents": -600}],
  "open": []}'
-- END OF MONTH
::jsonb, 'what the French sales report is made of, and the day that is not closed');
select is((select sum((d->>'net_cents')::bigint) || ' ' || sum((d->>'tax_cents')::bigint) from said, jsonb_array_elements(j->'days') d),
          (select sum(v.net_cents) || ' ' || sum(v.gross_cents - v.net_cents) from public.vat_return_lines(pg_temp.u(101), '2026-11-01', '2026-11-30') v where v.invoice_id is null),
  'the French report and the return come to the same cent');
select is(public.till_report_months_v1(pg_temp.u(101)), '["2026-11-01"]'::jsonb, 'November can be reported; October was declared without the till');

-- the books hold the open day once it is closed, and then all three agree
create function pg_temp.booked() returns text language sql as $$
  select concat_ws(' ', sum(c) filter (where role like 'revenue%'), sum(c) filter (where role = 'vat_output'))
    from (select l->>'role' as role, (l->>'credit_cents')::bigint - (l->>'debit_cents')::bigint as c
            from jsonb_array_elements(public.compute_postings(pg_temp.u(101), pg_temp.u(301), '2026-11-01', '2026-11-30')->'postings') p, jsonb_array_elements(p->'lines') l
           where p->>'kind' like 'till%') x $$;
select is(pg_temp.booked(), '7000 1200', 'the books wait for the day that is not closed');
insert into public.counter_day_closes(id, workspace_id, site_key, business_date, number, report) values (pg_temp.u(802), pg_temp.u(101), '802', '2026-11-28', 'Z802', '{}');
select pg_temp.put('counter_till_sessions', pg_temp.u(502), format($$state = 'closed', closed_at = '2026-11-28 20:00+01', day_close_id = %L, difference_minor = 0, banked_minor = 0, counted_minor = 0, expected_minor = 0$$, pg_temp.u(802)));
select is(pg_temp.booked(), (select sum(v.net_cents) || ' ' || sum(v.gross_cents - v.net_cents) from public.vat_return_lines(pg_temp.u(101), '2026-11-01', '2026-11-30') v where v.invoice_id is null),
  'after the close the books and the return come to the same cent');
select is(public.till_in_returns_v1(pg_temp.u(101), '2026-11-01', '2026-11-30')->'not_closed', '[]'::jsonb, 'and no day is named any more');

-- what is left out
select is(pg_temp.left_out('2026-10-01', '2026-10-31'), '1 1200 0 0', 'the sales of a period declared before stay listed as left out, with their sum');
select is(pg_temp.left_out('2026-11-01', '2026-11-30'), null, 'nothing of November is left out');
select is((select concat_ws(' ', sale_count, sale_minor, correction_count, correction_minor) from public.till_sales_not_in_documents_v1(pg_temp.u(101), '2026-10-01', '2026-11-30')),
  '4 14055 1 3600', 'a file written from the documents is still told of every sale');

-- an app of the last release asks one question for its VAT return and for its French sales report, which lacks the till
create function pg_temp.old_app(p_from date, p_to date) returns text language sql as $$
  select string_agg(concat_ws(' ', sale_count, sale_minor, correction_count, correction_minor), ' | ') from public.till_sales_left_out_v1(pg_temp.u(101), p_from, p_to) $$;
select throws_ok($$select * from public.till_sales_left_out_v1(pg_temp.u(101), '2026-11-01', '2026-11-30')$$, 'DKN02', null,
  'an app of the last release is not told that nothing is missing from the French report of a month with sales at the till');
select is(pg_temp.old_app('2026-09-01', '2026-09-30'), null, 'a month without a sale at the till is answered as before');
select is(pg_temp.old_app('2026-10-01', '2026-10-31'), '1 1200 0 0', 'and so is a month whose return was declared without the till');
select is(pg_temp.old_app('2026-10-01', '2026-12-31'), '1 1200 0 0', 'the return of a quarter is told of what it leaves out');
select pg_temp.put('workspaces', pg_temp.u(101), $$country_code = 'DE'$$);
select is(pg_temp.old_app('2026-11-01', '2026-11-30'), null, 'a business elsewhere has no French report to be wrong');
select pg_temp.put('workspaces', pg_temp.u(101), $$country_code = 'FR'$$);
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(77), 'role', 'authenticated')::text, true);
select throws_ok($$select * from public.till_sales_not_in_returns_v1(pg_temp.u(101), '2026-10-01', '2026-10-31')$$, 'DKN01', null, 'a stranger is told nothing');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

-- a return declared after the change is locked with the till in it; a receipt that comes later is a correction of the next
select isnt(public.save_vat_declaration(pg_temp.u(101), '2026-11-01', '2026-11-30'), null, 'November is prepared');
select lives_ok($$select public.mark_vat_declaration_submitted((pg_temp.declared('2026-11-01')).id, 'manual', 'FR-1')$$, 'and declared');
select is((select count(*) from public.vat_return_entries e where e.invoice_id is null), 4::bigint, 'with an entry for each day, rate and kind of the till');
select is(pg_temp.told('2026-12-01', '2026-12-31'), null, 'December corrects nothing, and October stays as it was declared');
select pg_temp.receipt(615, 'sale', '2026-11-29 10:00+01', 502, null, '[[20, 100, 20, "goods"]]', '[["cash", 120]]');
select is(pg_temp.told('2026-12-01', '2026-12-31'), 'late till 2026-11-29 20 S 100 20', 'a receipt of November that comes later is a correction in December');
select is((pg_temp.declared('2026-11-01')).total_vat_cents, 3255, 'the declared return keeps its figures');

-- the owner takes October in
select throws_ok(format($$select public.vat_declaration_take_till_v1(%L)$$, pg_temp.u(999)), 'DKN01', null, 'a return nobody has is refused');
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(2),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','2@tillreturn.test','',now(),now(),now());
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(202),pg_temp.u(101),pg_temp.u(2),false,true,'active');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true);
select throws_ok(format($$select public.vat_declaration_take_till_v1(%L)$$, pg_temp.u(901)), 'DKN01', null, 'only the owner takes the sales in');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);
select is(pg_temp.left_out('2026-10-01', '2026-10-31'), '1 1200 0 0', 'after the refusal they are still listed');
select ok(public.vat_declaration_take_till_v1(pg_temp.u(901)), 'the owner takes them in');
select ok(not public.vat_declaration_take_till_v1(pg_temp.u(901)), 'a second time changes nothing');
select is(pg_temp.told('2026-12-01', '2026-12-31'), 'late till 2026-10-15 20 S 1000 200 | late till 2026-11-29 20 S 100 20', 'December corrects October by them');
select is(pg_temp.left_out('2026-10-01', '2026-10-31'), null, 'and they are no longer left out');

-- a receipt that names a customer
select pg_temp.receipt(616, 'sale', '2026-12-05 10:00+01', 502, null, '[[20, 1000, 200, "service"]]', '[["cash", 1200]]');
select pg_temp.put('counter_receipts', pg_temp.u(616), format('financial_subject_id = %L', pg_temp.u(201)));
create function pg_temp.open_ones() returns text language sql as $$
  select string_agg(concat_ws(' ', o->>'number', o->>'reason'), ' | ') from jsonb_array_elements(public.till_in_returns_v1(pg_temp.u(101), '2026-12-01', '2026-12-31')->'open') o $$;
select is(pg_temp.open_ones(), 'R616 capacity_unknown', 'a named customer nobody described is not sorted');
update public.members set customer_capacity = 'business' where id = pg_temp.u(201);
select is(pg_temp.open_ones(), 'R616 till_sale_to_business', 'a business is no private person, and no e-invoice reports the receipt');
select is(jsonb_array_length(public.till_in_returns_v1(pg_temp.u(101), '2026-12-01', '2026-12-31')->'days'), 0, 'nothing of it is reported meanwhile');
select pg_temp.receipt(617, 'correction', '2026-12-06 10:00+01', null, 616, '[[20, 1000, 200, "service"]]', '[]');
select is(pg_temp.open_ones(), null, 'taken back whole it is no sale any more');
update public.members set customer_capacity = 'consumer' where id = pg_temp.u(201);
select is(jsonb_array_length(public.till_in_returns_v1(pg_temp.u(101), '2026-12-01', '2026-12-31')->'days'), 2, 'a customer who says to be a person is reported as one');

-- the financial figures
select is((select concat_ws(' ', k->>'till_sales_minor', k->>'till_corrections_minor', k->>'till_sales', k->>'till_received_minor', k->>'invoiced_minor')
             from public.kpi_finance_summary(pg_temp.u(101), '2026-11', '2026-11') k), '9375 3600 4 9375 12000', 'the till is a line of its own, beside what was invoiced');

-- 10,000 receipts in a quarter
insert into public.counter_receipts(workspace_id, state, kind, currency, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
select pg_temp.u(101), 'finalized', 'sale', 'EUR', 'B' || n, '{}', 120, 20, (select o.id from public.counter_country_operations o order by o.id limit 1),
       timestamptz '2025-01-02 09:00+01' + make_interval(mins => n * 12) from generate_series(1, 10000) n;
insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
select r.workspace_id, r.id, 1, 1, '{"vat_percent": 20, "vat_category": "S", "supply": "service"}', 100, 20, 120 from public.counter_receipts r where r.number like 'B%';
analyze public.counter_receipts; analyze public.counter_receipt_lines;
create temp table timed(what text, ms numeric);
do $$
declare t timestamptz := clock_timestamp();
begin
  perform * from public.vat_return_summary(pg_temp.u(101), '2025-01-01', '2025-03-31');
  insert into timed values ('return', extract(milliseconds from clock_timestamp() - t)); t := clock_timestamp();
  perform public.till_in_returns_v1(pg_temp.u(101), '2025-01-01', '2025-03-31');
  insert into timed values ('report', extract(milliseconds from clock_timestamp() - t)); t := clock_timestamp();
  perform public.till_report_months_v1(pg_temp.u(101));
  insert into timed values ('months', extract(milliseconds from clock_timestamp() - t));
end $$;
select diag((select string_agg(what || ' ' || round(ms) || ' ms', ', ') from timed));
select is((select total_vat_cents from public.vat_return_summary(pg_temp.u(101), '2025-01-01', '2025-03-31')), 200000, '10,000 receipts add up');
select ok((select max(ms) from timed) < 5000, 'and none of the three readings takes five seconds');
select * from finish();
rollback;
