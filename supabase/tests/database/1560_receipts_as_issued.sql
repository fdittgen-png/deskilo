-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The receipts of a till as issued, for the books of a country. March in Madrid: a run of two at two rates, a payment of an invoice that takes a
-- number between them and the next two, a sale one minute after midnight, a correction, a second series of numbers, a sale in another currency and
-- a receipt without its lines. At each rate the runs come to what the return holds of the till.
-- test/features/money/till_in_registers_test.dart reads the answer and the return between the marks below and makes the books of them.
begin;
select plan(11);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-' || lpad(n::text, 12, '0'))::uuid $$;
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(1),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','1@tillissued.test','',now(),now(),now()),
       (pg_temp.u(2),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','2@tillissued.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,vat_regime,feature_flags) values
 (pg_temp.u(101),'Madrid','ES','EUR','Europe/Madrid',pg_temp.u(1),'prod','vat_registered','{"moneyTab":true,"vatManagement":true,"vatDeclarations":true,"services":true,"invoicing":true,"standaloneInvoicing":true,"counterReceipts":true,"counterTillSessions":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values (pg_temp.u(201),pg_temp.u(101),pg_temp.u(1),true,true,'active');
delete from public.sites where workspace_id = pg_temp.u(101);
insert into public.sites(id,workspace_id,name,country_code,is_default) values (pg_temp.u(301),pg_temp.u(101),'Centro','ES',true);

-- a receipt with its number, its currency and its lines (percent, net, tax, category); without lines it has only its total
create function pg_temp.receipt(p_id int, p_number text, p_kind text, p_at timestamptz, p_corrects int, p_lines jsonb, p_currency text default 'EUR', p_kept boolean default true)
returns void language plpgsql as $$
begin
  insert into public.counter_receipts(id, workspace_id, state, kind, currency, corrects_receipt_id, number, frozen, total_minor, tax_minor, operation_id, finalized_at)
  select pg_temp.u(p_id), pg_temp.u(101), 'finalized', p_kind, p_currency, pg_temp.u(p_corrects), p_number, '{}'::jsonb,
         sum((l->>1)::bigint + (l->>2)::bigint), sum((l->>2)::bigint),
         (select o.id from public.counter_country_operations o order by o.id limit 1), p_at
    from jsonb_array_elements(p_lines) l;
  if p_kept then
    insert into public.counter_receipt_lines(workspace_id, receipt_id, line_no, quantity, frozen, net_minor, tax_minor, gross_minor)
    select pg_temp.u(101), pg_temp.u(p_id), n, 1,
           jsonb_build_object('vat_percent', l->0, 'vat_category', coalesce(l->>3, 'S'), 'supply', 'goods', 'commercial', jsonb_build_object('supply', 'goods')),
           (l->>1)::bigint, (l->>2)::bigint, (l->>1)::bigint + (l->>2)::bigint
      from jsonb_array_elements(p_lines) with ordinality x(l, n);
  end if;
end $$;
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);

select is(public.till_receipts_issued_v1(pg_temp.u(101), '2026-03-01', '2026-03-31'), '{"currency": "EUR", "entries": [], "unsplit": []}'::jsonb,
  'a business that sold nothing at a till has nothing to enter');

insert into public.invoices(id, workspace_id, site_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name,
                            signature, kind, period, issued_at, vat_totals, legal_snapshot)
values (pg_temp.u(1001), pg_temp.u(101), pg_temp.u(301), pg_temp.u(201), pg_temp.u(201), 'F-1', 'Mesa', '[{"label": "Mesa", "amount_cents": 12100, "vat_percent": 21}]',
        12100, 'EUR', 'M', 'Madrid', 'M', 's', 'full', '2026-03', '2026-03-10 09:00+01', '[{"percent": 21, "category": "S"}]',
        '{"seller_country": "ES", "vat_exigibility": "payment"}');
insert into public.invoice_matches(workspace_id, invoice_id, paid_cents, resolution, matched_at) values (pg_temp.u(101), pg_temp.u(1001), 12100, 'exact', '2026-03-10 12:30+01');

select pg_temp.receipt(601, 'A2026-0001', 'sale', '2026-03-10 10:00+01', null, '[[21, 1000, 210], [10, 500, 50]]');
select pg_temp.receipt(602, 'A2026-0002', 'sale', '2026-03-10 12:00+01', null, '[[21, 333, 70]]');
select pg_temp.receipt(603, 'A2026-0003', 'payment', '2026-03-10 12:30+01', null, '[[0, 12100, 0]]');
select pg_temp.receipt(604, 'A2026-0004', 'sale', '2026-03-10 13:00+01', null, '[[10, 909, 91]]');
select pg_temp.receipt(605, 'A2026-0005', 'sale', '2026-03-10 23:59+01', null, '[[21, 100, 21]]');
select pg_temp.receipt(606, 'A2026-0006', 'sale', '2026-03-11 00:01+01', null, '[[21, 200, 42]]');
select pg_temp.receipt(607, 'A2026-0007', 'correction', '2026-03-11 09:00+01', 602, '[[21, 333, 70]]');
select pg_temp.receipt(608, 'A2026-0008', 'sale', '2026-03-11 09:30+01', null, '[[21, 400, 84]]');
select pg_temp.receipt(609, 'B-0009', 'sale', '2026-03-11 10:00+01', null, '[[21, 150, 32]]');
select pg_temp.receipt(610, 'B-0010', 'sale', '2026-03-11 10:30+01', null, '[[21, 150, 31], [0, 700, 0, "E"]]');
select pg_temp.receipt(611, 'B-0011', 'sale', '2026-03-11 11:00+01', null, '[[21, 500, 105]]', 'CHF');
select pg_temp.receipt(612, 'B-0012', 'sale', '2026-03-11 11:30+01', null, '[[21, 700, 140]]', 'EUR', false);
select pg_temp.receipt(613, 'B-0013', 'sale', '2026-03-31 23:59+02', null, '[[21, 1000, 210]]');
select pg_temp.receipt(614, 'B-0014', 'sale', '2026-04-01 00:01+02', null, '[[21, 1000, 210]]');

create temp table said as select public.till_receipts_issued_v1(pg_temp.u(101), '2026-03-01', '2026-03-31') as j;
select is((select j from said),
-- MONTH
'{"currency": "EUR",
  "entries": [
   {"day": "2026-03-10", "first": "A2026-0001", "last": "A2026-0002", "receipts": 2, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 1333, "gross_cents": 1613}, {"percent": 10, "category": "S", "net_cents": 500, "gross_cents": 550}]},
   {"day": "2026-03-10", "first": "A2026-0004", "last": "A2026-0005", "receipts": 2, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 100, "gross_cents": 121}, {"percent": 10, "category": "S", "net_cents": 909, "gross_cents": 1000}]},
   {"day": "2026-03-11", "first": "A2026-0006", "last": "A2026-0006", "receipts": 1, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 200, "gross_cents": 242}]},
   {"day": "2026-03-11", "first": "A2026-0007", "last": "A2026-0007", "receipts": 1, "currency": "EUR", "left_out": false, "corrects": "A2026-0002", "corrected_on": "2026-03-10",
    "rates": [{"percent": 21, "category": "S", "net_cents": -333, "gross_cents": -403}]},
   {"day": "2026-03-11", "first": "A2026-0008", "last": "A2026-0008", "receipts": 1, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 400, "gross_cents": 484}]},
   {"day": "2026-03-11", "first": "B-0009", "last": "B-0010", "receipts": 2, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 300, "gross_cents": 363}, {"percent": 0, "category": "E", "net_cents": 700, "gross_cents": 700}]},
   {"day": "2026-03-11", "first": "B-0011", "last": "B-0011", "receipts": 1, "currency": "CHF", "left_out": true, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 500, "gross_cents": 605}]},
   {"day": "2026-03-31", "first": "B-0013", "last": "B-0013", "receipts": 1, "currency": "EUR", "left_out": false, "corrects": "", "corrected_on": null,
    "rates": [{"percent": 21, "category": "S", "net_cents": 1000, "gross_cents": 1210}]}],
  "unsplit": [{"day": "2026-03-11", "till": "", "number": "B-0012", "currency": "EUR", "total_cents": 840}]}'
-- END OF MONTH
::jsonb, 'a run for each day and series without a gap in its numbers, a correction by itself, and what the return leaves out marked');

select results_eq(
  $$ select (r ->> 'percent')::numeric, r ->> 'category', sum((r ->> 'gross_cents')::bigint)::bigint, sum((r ->> 'net_cents')::bigint)::bigint
       from said, jsonb_array_elements(j -> 'entries') e, jsonb_array_elements(e -> 'rates') r where not (e ->> 'left_out')::boolean group by 1, 2 order by 1, 2 $$,
  $$ select a.percent, a.category, sum(a.gross_cents)::bigint, sum(a.net_cents)::bigint from public.vat_return_amounts(pg_temp.u(101), '2026-03-01', '2026-03-31') a
      where a.invoice_id is null group by 1, 2 order by 1, 2 $$,
  'at each rate the runs come to what the return holds of the till');
select results_eq(
  $$ select (e ->> 'day')::date, (e ->> 'left_out')::boolean, sum((r ->> 'gross_cents')::bigint)::bigint, sum((r ->> 'net_cents')::bigint)::bigint
       from said, jsonb_array_elements(j -> 'entries') e, jsonb_array_elements(e -> 'rates') r group by 1, 2 order by 1, 2 $$,
  $$ select v.day, v.left_out, sum(v.gross_cents)::bigint, sum(v.net_cents)::bigint from public.till_vat_receipts(pg_temp.u(101), '2026-03-01', '2026-03-31') v
      group by 1, 2 order by 1, 2 $$,
  'and on each day to the rows the return is made of, with what it leaves out');
select is((select jsonb_agg(jsonb_build_object('percent', x.percent, 'net_cents', x.net, 'gross_cents', x.gross) order by x.percent desc)
             from (select a.percent, sum(a.net_cents)::bigint as net, sum(a.gross_cents)::bigint as gross
                     from public.vat_return_amounts(pg_temp.u(101), '2026-03-01', '2026-03-31') a group by 1) x),
-- RETURN
'[{"percent": 21, "net_cents": 13000, "gross_cents": 15730}, {"percent": 10, "net_cents": 1409, "gross_cents": 1550}, {"percent": 0, "net_cents": 700, "gross_cents": 700}]'
-- END OF RETURN
::jsonb, 'the return of the same month, with the invoice paid at the till in it once');

select is(public.till_receipts_issued_v1(pg_temp.u(101), '2026-04-01', '2026-04-30') #>> '{entries,0,first}', 'B-0014',
  'a sale one minute after midnight belongs to the new month of the business');

-- a suffix with a digit in it is no part of the count
update public.number_sequences set suffix = '/T1' where workspace_id = pg_temp.u(101) and journal = 'receipt';
insert into public.number_sequences(workspace_id, journal, prefix, date_part, reset, suffix) values (pg_temp.u(101), 'receipt', 'C-', 'year', 'yearly', '/T1') on conflict do nothing;
select pg_temp.receipt(620, 'C-9999/T1', 'sale', '2026-05-04 10:00+02', null, '[[21, 100, 21]]');
select pg_temp.receipt(621, 'C-10000/T1', 'sale', '2026-05-04 11:00+02', null, '[[21, 100, 21]]');
select pg_temp.receipt(622, 'SIN', 'sale', '2026-05-04 12:00+02', null, '[[21, 100, 21]]');
select results_eq($$ select e ->> 'first', e ->> 'last' from jsonb_array_elements(public.till_receipts_issued_v1(pg_temp.u(101), '2026-05-01', '2026-05-31') -> 'entries') e $$,
  $$ values ('C-9999/T1', 'C-10000/T1'), ('SIN', 'SIN') $$, 'a run goes on over the next digit and before a suffix; a number without digits stands by itself');

select throws_ok($$ select public.till_receipts_issued_v1(pg_temp.u(101), '2026-03-31', '2026-03-01') $$, 'DKN02', null, 'a period runs forward');
select ok(has_function_privilege('authenticated', 'public.till_receipts_issued_v1(uuid, date, date)', 'execute'), 'a person signed in may ask');
select ok(not has_function_privilege('anon', 'public.till_receipts_issued_v1(uuid, date, date)', 'execute'), 'nobody else may');
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true) is not null as signed_in;
select throws_ok($$ select public.till_receipts_issued_v1(pg_temp.u(101), '2026-03-01', '2026-03-31') $$, null, null, 'somebody outside the business reads nothing of it');
select * from finish();
rollback;
