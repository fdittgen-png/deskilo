-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The till day by day beside the return. November in Rennes: two rates on the 14th at the front till and a sale at the till on the hill, one of
-- them corrected on the 20th, an invoice paid at the till on the 10th, the 28th not closed, a sale in another currency and a receipt without its
-- lines. The list of the till comes to the sums of the return at each rate. test/features/money/vat_report_till_test.dart reads the answer
-- between the two marks below and makes the list of it.
begin;
select plan(9);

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
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(1), 'role', 'authenticated')::text, true);


insert into public.setting_values(scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"');

select is(public.till_vat_days_v1(pg_temp.u(101), '2026-11-01', '2026-11-30'), '{"currency": "EUR", "days": [], "unsplit": []}'::jsonb,
  'a business that sold nothing at a till has no day');
select is(public.till_sale_years_v1(pg_temp.u(101)), '[]'::jsonb, 'and no year');

insert into public.invoices(id, workspace_id, site_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name,
                            signature, kind, period, issued_at, vat_totals, legal_snapshot)
values (pg_temp.u(1001), pg_temp.u(101), pg_temp.u(301), pg_temp.u(201), pg_temp.u(201), 'F-1', 'Desk', '[{"label": "Desk", "amount_cents": 12000, "vat_percent": 20}]',
        12000, 'EUR', 'M', 'Rennes', 'M', 's', 'full', '2026-11', '2026-11-10 09:00+01', '[{"percent": 20, "category": "S"}]',
        '{"seller_country": "FR", "vat_exigibility": "payment"}');
insert into public.invoice_matches(workspace_id, invoice_id, paid_cents, resolution, matched_at) values (pg_temp.u(101), pg_temp.u(1001), 12000, 'exact', '2026-11-10 10:00+01');
select pg_temp.receipt(602, 'payment', '2026-11-10 10:00+01', null, null, '[[0, 12000, 0, "service"]]', '[["cash", 12000]]');

select pg_temp.session(501, 401, 801, '2026-11-14', 0, 0);
select pg_temp.receipt(611, 'sale', '2026-11-14 10:00+01', 501, null, '[[20, 5000, 1000, "goods"], [20, 3000, 600, "service"]]', '[["cash", 9600]]');
select pg_temp.receipt(612, 'sale', '2026-11-14 23:59+01', 501, null, '[[10, 2000, 200, "service"]]', '[["card", 2200]]');
select pg_temp.session(503, 402, 803, '2026-11-14', 0, 0);
select pg_temp.receipt(615, 'sale', '2026-11-14 11:00+01', 503, null, '[[20, 1000, 200, "goods"]]', '[["cash", 1200]]');
select pg_temp.receipt(613, 'correction', '2026-11-20 10:00+01', null, 611, '[[20, 3000, 600, "service"]]', '[]');
select pg_temp.session(502, 401, null, null, null, null);
select pg_temp.receipt(614, 'sale', '2026-11-28 10:00+01', 502, null, '[[5.5, 1000, 55, "goods"]]', '[["cash", 1055]]');
select pg_temp.receipt(616, 'sale', '2026-11-14 12:00+01', 501, null, '[[20, 500, 100, "goods"]]', '[["cash", 600]]');
select pg_temp.receipt(617, 'sale', '2026-11-14 13:00+01', 501, null, '[[20, 700, 140, "goods"]]', '[["cash", 840]]');
do $$ begin
  alter table public.counter_receipts disable trigger user;
  alter table public.counter_receipt_lines disable trigger user;
  update public.counter_receipts set currency = 'CHF' where id = pg_temp.u(616);
  delete from public.counter_receipt_lines where receipt_id = pg_temp.u(617);
  alter table public.counter_receipts enable trigger user;
  alter table public.counter_receipt_lines enable trigger user;
end $$;

create temp table said as select public.till_vat_days_v1(pg_temp.u(101), '2026-11-01', '2026-11-30') as j;
select is((select j from said),
-- MONTH
'{"currency": "EUR",
  "days": [
   {"day": "2026-11-14", "till": "Front", "number": "Z801", "reverses": "", "receipts": 2, "currency": "EUR", "open": false, "left_out": false,
    "rates": [{"percent": 20, "category": "S", "net_cents": 8000, "gross_cents": 9600}, {"percent": 10, "category": "S", "net_cents": 2000, "gross_cents": 2200}]},
   {"day": "2026-11-14", "till": "Front", "number": "Z801", "reverses": "", "receipts": 1, "currency": "CHF", "open": false, "left_out": true,
    "rates": [{"percent": 20, "category": "S", "net_cents": 500, "gross_cents": 600}]},
   {"day": "2026-11-14", "till": "Hill", "number": "Z803", "reverses": "", "receipts": 1, "currency": "EUR", "open": false, "left_out": false,
    "rates": [{"percent": 20, "category": "S", "net_cents": 1000, "gross_cents": 1200}]},
   {"day": "2026-11-20", "till": "Front", "number": "R613", "reverses": "R611", "receipts": 1, "currency": "EUR", "open": false, "left_out": false,
    "rates": [{"percent": 20, "category": "S", "net_cents": -3000, "gross_cents": -3600}]},
   {"day": "2026-11-28", "till": "Front", "number": "R614", "reverses": "", "receipts": 1, "currency": "EUR", "open": true, "left_out": false,
    "rates": [{"percent": 5.5, "category": "S", "net_cents": 1000, "gross_cents": 1055}]}],
  "unsplit": [{"day": "2026-11-14", "till": "Front", "number": "R617", "currency": "EUR", "total_cents": 840}]}'
-- END OF MONTH
::jsonb, 'one entry for each day of a till and each correction, by the number the books give it, with what the return leaves out marked');

select results_eq(
  $$ select (r ->> 'percent')::numeric, r ->> 'category', sum((r ->> 'gross_cents')::bigint)::bigint, sum((r ->> 'net_cents')::bigint)::bigint
       from said, jsonb_array_elements(j -> 'days') d, jsonb_array_elements(d -> 'rates') r where not (d ->> 'left_out')::boolean group by 1, 2 order by 1, 2 $$,
  $$ select a.percent, a.category, sum(a.gross_cents)::bigint, sum(a.net_cents)::bigint from public.vat_return_amounts(pg_temp.u(101), '2026-11-01', '2026-11-30') a
      where a.invoice_id is null group by 1, 2 order by 1, 2 $$,
  'at each rate the days come to what the return holds of the till');
select is((select count(*)::int from public.vat_return_amounts(pg_temp.u(101), '2026-11-01', '2026-11-30') a where a.invoice_id is not null), 1,
  'the invoice paid at the till is in the return once, as the invoice');

select pg_temp.receipt(620, 'sale', '2028-01-01 00:01+01', null, null, '[[20, 1000, 200, "goods"]]', '[["cash", 1200]]');
select pg_temp.receipt(621, 'payment', '2029-03-01 10:00+01', null, null, '[[0, 1200, 0, "service"]]', '[["cash", 1200]]');
select is(public.till_sale_years_v1(pg_temp.u(101)), '[2028, 2026]'::jsonb,
  'the years with a sale, on the days of the business and the newest first; an invoice paid at the till is no sale');
select is(public.till_vat_days_v1(pg_temp.u(101), '2028-01-01', '2028-01-31') #>> '{days,0,number}', 'R620',
  'a day without a close is called by its first receipt, as the books call it');

select throws_ok($$ select public.till_vat_days_v1(pg_temp.u(101), '2026-11-30', '2026-11-01') $$, 'DKN02', null, 'a period runs forward');
insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
values (pg_temp.u(2),'00000000-0000-0000-0000-000000000000','authenticated','authenticated','2@tillreturn.test','',now(),now(),now());
select set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(2), 'role', 'authenticated')::text, true) is not null as signed_in;
select throws_ok($$ select public.till_sale_years_v1(pg_temp.u(101)) $$, null, null, 'somebody outside the business reads nothing of it');
select * from finish();
rollback;
