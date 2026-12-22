-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Goods and services in the books, the same documents to the cent as test/features/money/goods_postings_test.dart: a
-- service of 100.00 and goods of 50.00 at 20 %, goods of 20.00 at 5.5 %, and mugs bought for resale at 36.00. A book
-- that maps neither kind has the journal it always had; mapped from 1 July, the kinds change no document of before.
begin;
select plan(14);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at) values
 ('00000000-0000-4000-8000-0000086900a1','00000000-0000-0000-0000-000000000000','authenticated','authenticated','a1@goods.test','',now(),now(),now());
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,invoice_legal) values
 ('00000000-0000-4000-8000-0000086900b1','Goods','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000086900a1','dev',
  '{"moneyTab":true,"invoicing":true,"accountingBook":true,"purchases":true,"inputVat":true,"vatManagement":true}',
  '{"vat_tax_point":"invoice","vat_exigibility":"invoice"}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000086900c1','00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900a1',true,true,'active');
insert into public.sites(id,workspace_id,name,legal_id,country_code,is_default) values
 ('00000000-0000-4000-8000-0000086900d1','00000000-0000-4000-8000-0000086900b1','Shop','111','FR',true);
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000086900f1','00000000-0000-4000-8000-0000086900b1','1','Mugs SA','active');

create function pg_temp.vt(p numeric, n int, v int) returns jsonb language sql as $$
  select jsonb_build_object('percent', p, 'category', 'S', 'gross_cents', n + v, 'net_cents', n, 'vat_cents', v);
$$;
create function pg_temp.ln(p_supply text, n int, v int, p numeric) returns jsonb language sql as $$
  select jsonb_build_object('kind', case p_supply when 'goods' then 'goods' else 'service' end, 'label', p_supply,
    'amount_cents', n + v, 'vat_percent', p, 'vat_category', 'S', 'supply', p_supply,
    'commercial', jsonb_build_object('version', 1, 'supply', p_supply, 'amounts', jsonb_build_object('currency', 'EUR',
      'net_minor', n::text, 'tax_minor', v::text, 'gross_minor', (n + v)::text, 'rule', 'half_up_per_line')));
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;
insert into public.invoices (id, workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency,
                             member_name, workspace_name, issuer_name, signature, issued_at, site_id, vat_totals) values
 ('00000000-0000-4000-8000-0000086900e1','00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900c1','00000000-0000-4000-8000-0000086900c1','GS-1','T',
  jsonb_build_array(pg_temp.ln('general',10000,2000,20), pg_temp.ln('goods',5000,1000,20), pg_temp.ln('goods',2000,110,5.5)),
  20110,'EUR','Ana','w','Flo','sig','2026-03-05 10:00+00','00000000-0000-4000-8000-0000086900d1',
  jsonb_build_array(pg_temp.vt(20,15000,3000), pg_temp.vt(5.5,2000,110))),
 ('00000000-0000-4000-8000-0000086900e7','00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900c1','00000000-0000-4000-8000-0000086900c1','GS-7','T',
  jsonb_build_array(pg_temp.ln('general',10000,2000,20), pg_temp.ln('goods',5000,1000,20), pg_temp.ln('goods',2000,110,5.5)),
  20110,'EUR','Ana','w','Flo','sig','2026-07-05 10:00+00','00000000-0000-4000-8000-0000086900d1',
  jsonb_build_array(pg_temp.vt(20,15000,3000), pg_temp.vt(5.5,2000,110)));

insert into public.purchase_documents (id, workspace_id, kind, state, currency, supplier_id, submitter_member_id,
                                       payer_kind, original_date, received_on, original_reference) values
 ('00000000-0000-4000-8000-000008690091','00000000-0000-4000-8000-0000086900b1','bill','draft','EUR','00000000-0000-4000-8000-0000086900f1','00000000-0000-4000-8000-0000086900c1','unpaid','2026-03-10','2026-03-10','B-1'),
 ('00000000-0000-4000-8000-000008690097','00000000-0000-4000-8000-0000086900b1','bill','draft','EUR','00000000-0000-4000-8000-0000086900f1','00000000-0000-4000-8000-0000086900c1','unpaid','2026-07-10','2026-07-10','B-7');
insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, gross_cents, net_cents, tax_cents,
                                   tax_rate_percent, recoverable_tax_cents, nonrecoverable_tax_cents, recognition_kind)
select '00000000-0000-4000-8000-0000086900b1', d::uuid, n, k, 3600, 3000, 600, 20, 600, 0, k
  from unnest(array['00000000-0000-4000-8000-000008690091','00000000-0000-4000-8000-000008690097']) d,
       unnest(array['stock','operating']) with ordinality x(k, n);
insert into public.purchase_obligations (workspace_id, purchase_id, creditor_kind, creditor_supplier_id, amount_cents,
                                         currency, state)
select '00000000-0000-4000-8000-0000086900b1', d::uuid, 'supplier', '00000000-0000-4000-8000-0000086900f1', 7200, 'EUR', 'open'
  from unnest(array['00000000-0000-4000-8000-000008690091','00000000-0000-4000-8000-000008690097']) d;
update public.purchase_documents set state = 'approved', decided_by_member_id = '00000000-0000-4000-8000-0000086900c1', decided_at = now()
 where workspace_id = '00000000-0000-4000-8000-0000086900b1';

create function pg_temp.map(p_role text, p_code text, p_kind text, p_from date) returns jsonb language sql as $$
  select public.save_book_mapping('00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900d1', p_role,
    (public.save_book_account('00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900d1', null, p_code, p_code, p_kind, true, 'manual', 0) ->> 'id')::uuid,
    p_from, 0);
$$;
create function pg_temp.journal(p_from date, p_to date) returns jsonb language sql as $$
  select public.compute_postings('00000000-0000-4000-8000-0000086900b1','00000000-0000-4000-8000-0000086900d1', p_from, p_to);
$$;
create function pg_temp.lines(p_journal jsonb, p_number text) returns text language sql as $$
  select string_agg((l ->> 'account_code') || ':' ||
           case when (l ->> 'debit_cents')::bigint > 0 then 'D' || (l ->> 'debit_cents') else 'C' || (l ->> 'credit_cents') end,
           ',' order by n)
    from jsonb_array_elements(p_journal -> 'postings') p, jsonb_array_elements(p -> 'lines') with ordinality z(l, n)
   where p ->> 'document_number' = p_number;
$$;
grant execute on all functions in schema pg_temp to authenticated, anon;

select set_config('request.jwt.claims','{"sub":"00000000-0000-4000-8000-0000086900a1","role":"authenticated"}',true);
set local role authenticated;
do $$ begin
  perform pg_temp.map('customers','411','asset','2026-01-01');
  perform pg_temp.map('revenue','706','income','2026-01-01');
  perform pg_temp.map('vat_output','44571','liability','2026-01-01');
  perform pg_temp.map('vat_input','44566','asset','2026-01-01');
  perform pg_temp.map('suppliers','401','liability','2026-01-01');
  perform pg_temp.map('expenses','606','expense','2026-01-01');
end $$;

select is(pg_temp.journal('2026-01-01','2026-12-31') -> 'blockers', '[{"block": "unmappedRole", "subject": "stock"}]'::jsonb,
  'without either kind, goods for resale wait for the stock account as before, and nothing names the new kinds');
do $$ begin perform pg_temp.map('stock','370','asset','2026-01-01'); end $$;
select set_config('t.before', pg_temp.journal('2026-01-01','2026-06-30')::text, true);
select is(pg_temp.lines(current_setting('t.before')::jsonb, 'GS-1'), '411:D20110,706:C15000,44571:C3000,706:C2000,44571:C110',
  'a book that does not map the sale of goods books them with the revenue, one line per rate');
select is(pg_temp.lines(current_setting('t.before')::jsonb, 'B-1'),
  '370:D3000,44566:D600,606:D3000,44566:D600,401:C7200', 'and goods for resale to the stock');
select is(current_setting('t.before')::jsonb -> 'blockers', '[]'::jsonb, 'neither kind is asked for');

do $$ begin
  perform pg_temp.map('revenue_goods','707','income','2026-07-01');
  perform pg_temp.map('purchases_goods','607','expense','2026-07-01');
end $$;
select is(pg_temp.journal('2026-01-01','2026-06-30'), current_setting('t.before')::jsonb,
  'a kind mapped from 1 July leaves the journal of the first half as it was');
select set_config('t.after', pg_temp.journal('2026-07-01','2026-12-31')::text, true);
select is(pg_temp.lines(current_setting('t.after')::jsonb, 'GS-7'), '411:D20110,706:C10000,44571:C2000,707:C5000,44571:C1000,707:C2000,44571:C110',
  'from that day goods have their own account, each tax right after its base');
select is(pg_temp.lines(current_setting('t.after')::jsonb, 'B-7'),
  '607:D3000,44566:D600,606:D3000,44566:D600,401:C7200', 'and a purchase for resale is a purchase of goods');
select is(current_setting('t.after')::jsonb -> 'blockers', '[]'::jsonb, 'nothing blocks');
select is((select sum((l ->> 'debit_cents')::bigint - (l ->> 'credit_cents')::bigint)
             from jsonb_array_elements(current_setting('t.after')::jsonb -> 'postings') p,
                  jsonb_array_elements(p -> 'lines') l), 0::numeric, 'every entry balances');

do $$ begin perform pg_temp.map('revenue_goods:reduced','7071','income','2026-07-01'); end $$;
select is(pg_temp.lines(pg_temp.journal('2026-07-01','2026-12-31'), 'GS-7'),
  '411:D20110,706:C10000,44571:C2000,707:C5000,44571:C1000,7071:C2000,44571:C110',
  'the sale of goods takes an account per rate group, as the revenue does');
select throws_ok($$select pg_temp.map('revenue_goods','7072','expense','2026-08-01')$$, '22023', null,
  'the sale of goods books to an income account only');

reset role;
select is((select string_agg(value ->> 'account', ',' order by key) from public.tax_reference
            where domain = 'account_map' and country = 'FR' and value ->> 'role' in ('revenue_goods', 'purchases_goods')),
  '707000,607000', 'the French suggested chart keeps goods apart');
select is((select count(*)::int from public.tax_reference
            where domain = 'account_map' and country <> 'FR' and value ->> 'role' in ('revenue_goods', 'purchases_goods')),
  0, 'the other countries keep one account');
select ok(not has_function_privilege('authenticated', 'public.posting_sale_lines(uuid, date, text, bigint, bigint, text, jsonb)', 'execute')
      and not has_function_privilege('authenticated', 'public.posting_goods_role(uuid, text, text, text, date)', 'execute')
      and not has_function_privilege('authenticated', 'public.posting_goods_part(jsonb, numeric, text)', 'execute'),
  'the helpers answer the engine only');

select * from finish();
rollback;
