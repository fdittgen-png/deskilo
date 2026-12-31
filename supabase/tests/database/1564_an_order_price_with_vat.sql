-- SPDX-License-Identifier: AGPL-3.0-or-later
-- 1564: the price of a line of a purchase order may have the VAT in it. The line keeps the price as typed, its amount before VAT is the one
-- an invoice line of that price has, and a supplier's bill of the same amount with VAT agrees with the order.
begin;
select plan(24);

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000058142'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@orders-with-vat.test','',now(),now(),now()
  from unnest(array['a1','a2','a9']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,role_permissions,feature_flags) values
 ('00000000-0000-4000-8000-0000058142b1','Orders','FR','EUR','Europe/Paris','00000000-0000-4000-8000-0000058142a1','prod',
  '{"member":["approveExpenses","viewFinances"]}',
  '{"moneyTab":true,"services":true,"purchases":true,"purchaseOrders":true}');
insert into public.members(id,workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000058142c1','00000000-0000-4000-8000-0000058142b1','00000000-0000-4000-8000-0000058142a1',true,true,'active'),
 ('00000000-0000-4000-8000-0000058142c2','00000000-0000-4000-8000-0000058142b1','00000000-0000-4000-8000-0000058142a2',false,false,'active');
insert into public.suppliers (id, workspace_id, supplier_number, name, status) values
 ('00000000-0000-4000-8000-0000058142f1','00000000-0000-4000-8000-0000058142b1','1','Alpha','active'),
 ('00000000-0000-4000-8000-0000058142f2','00000000-0000-4000-8000-0000058142b1','2','Beta','active');

create function pg_temp.u(p text) returns uuid language sql as $$
  select ('00000000-0000-4000-8000-0000058142' || p)::uuid;
$$;
-- the business's day, for a person who may not ask for it
create function pg_temp.today() returns date language sql security definer as $$
  select public.workspace_today(pg_temp.u('b1'));
$$;
create function pg_temp.as_user(p_user text, p_sql text) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true);
  execute p_sql into v;
  return v;
end;
$$;
create function pg_temp.err(p_user text, p_sql text) returns text language plpgsql as $$
begin
  perform pg_temp.as_user(p_user, p_sql);
  return '';
exception when others then
  return sqlstate || ' ' || sqlerrm;
end;
$$;

insert into public.vat_rates (workspace_id, label, percent, category, is_default, active, valid_from) values
 (pg_temp.u('b1'), 'Normal 20 %', 20, 'S', true, true, '2000-01-01'), (pg_temp.u('b1'), 'Reduced 5.5 %', 5.5, 'S', false, true, '2000-01-01') on conflict do nothing;
create function pg_temp.lines(p_lines jsonb, p_order jsonb default null) returns jsonb language sql as $$
  select pg_temp.as_user('a1', format('select public.save_purchase_order_v1(%L, %L, %s, %L::jsonb)', pg_temp.u('b1'), gen_random_uuid(),
    coalesce(p_order ->> 'revision', '0'), jsonb_strip_nulls(jsonb_build_object('supplier_id', pg_temp.u('f1'), 'order_id', p_order -> 'id', 'lines', p_lines))));
$$;
create function pg_temp.line(p_words text, p_quantity numeric, p_price int, p_more jsonb) returns jsonb language sql as $$
  select jsonb_build_object('description', p_words, 'quantity', p_quantity, 'unit_price_cents', p_price) || p_more;
$$;
-- sends an order and takes in [p_quantity] of its first line
create function pg_temp.arrived(p_order jsonb, p_quantity numeric) returns jsonb language plpgsql as $$
declare v jsonb;
begin
  v := pg_temp.as_user('a1', format('select public.mark_purchase_order_sent_v1(%L, %L, %s, %L)', pg_temp.u('b1'), p_order ->> 'id', p_order ->> 'revision', gen_random_uuid()));
  perform pg_temp.as_user('a1', format('select public.record_purchase_order_receipt_v1(%L, %L, %s, %L, %L::jsonb, %L, %L)', pg_temp.u('b1'), v ->> 'id', v ->> 'revision',
    pg_temp.today(), jsonb_build_array(jsonb_build_object('line_no', 1, 'quantity', p_quantity)), '', gen_random_uuid()));
  return public.purchase_order_json((v ->> 'id')::uuid);
end;
$$;
-- whether a bill for the order, of lines with these amounts with VAT and their tax, agrees with it, and what was expected before VAT
create function pg_temp.bill(p_order jsonb, p_gross int[], p_tax int[]) returns text language plpgsql as $$
declare v uuid; r record;
begin
  insert into public.purchase_documents (workspace_id, kind, state, supplier_id, original_reference, currency, submitter_member_id, payer_kind, purchase_order_id)
  values (pg_temp.u('b1'), 'bill', 'draft', pg_temp.u('f1'), gen_random_uuid()::text, 'EUR', pg_temp.u('c1'), 'unpaid', (p_order ->> 'id')::uuid) returning id into v;
  insert into public.purchase_lines (workspace_id, purchase_id, line_no, description, gross_cents, net_cents, tax_cents, tax_rate_percent)
  select pg_temp.u('b1'), v, n, 'Goods', g, g - t, t, 20 from unnest(p_gross, p_tax) with ordinality x(g, t, n);
  select * into r from public.purchase_variance(v);
  delete from public.purchase_lines where purchase_id = v;
  delete from public.purchase_documents where id = v;
  return r.agrees::text || ' ' || r.expected_cents;
end;
$$;
-- to the cent
insert into public.setting_values (scope, workspace_id, key, value)
values ('workspace', pg_temp.u('b1'), 'purchase.variance_tolerance_percent', '0');
create temp table o (name text primary key, j jsonb);
grant all on o to public;

insert into o select 'two', pg_temp.lines(jsonb_build_array(pg_temp.line('Chair', 2, 17000, '{"vat_rate_percent": 20, "price_gross": true}')));
select is((select j #> '{lines,0}' ->> 'unit_price_cents' from o where name = 'two'), '17000', 'the price stays as typed');
select is((select j #> '{lines,0,price_gross}' from o where name = 'two'), 'true'::jsonb, 'and says that the VAT is in it');
select is((select j #>> '{lines,0,gross_cents}' from o where name = 'two'), '34000', 'two at 170.00 are 340.00');
select is((select j #>> '{lines,0,net_cents}' from o where name = 'two'), '28333', 'and 283.33 before VAT');
select is((select t #>> '{lines,0,unit_price_cents}' || ' ' || (t ->> 'net_cents') from (select public.interworkspace_purchase_terms(p) t from public.purchase_orders p, o
            where o.name = 'two' and p.id = (o.j ->> 'id')::uuid) x), '14167 28333', 'a linked business reads the price before VAT in whole cents');

-- an app of before saves it again without the key
update o set j = pg_temp.lines(jsonb_build_array(pg_temp.line('Chair', 3, 17000, '{"vat_rate_percent": 20}')), j) where name = 'two';
select is((select j #>> '{lines,0,gross_cents}' from o where name = 'two'), '51000', 'a line saved again without the key keeps its choice');
update o set j = pg_temp.lines(jsonb_build_array(pg_temp.line('Chair', 2, 17000, '{"vat_rate_percent": 20, "price_gross": true}')), j) where name = 'two';

update o set j = pg_temp.arrived(j, 2) where name = 'two';
select is((select j ->> 'accepted_cents' from o where name = 'two'), '28333', 'what arrived is worth 283.33 before VAT');
select is(pg_temp.bill((select j from o where name = 'two'), '{34000}', '{5667}'), 'true 28333', 'a bill of 340.00 agrees');
select is(pg_temp.bill((select j from o where name = 'two'), '{17000,17000}', '{2833,2833}'), 'true 28333', 'also with the tax rounded for each piece');
select is(pg_temp.bill((select j from o where name = 'two'), '{34001}', '{5667}'), 'false 28333', 'a bill of 340.01 does not');
select is(pg_temp.bill((select j from o where name = 'two'), '{34000}', '{0}'), 'false 28333', 'nor one of 340.00 without VAT');
select is(pg_temp.bill((select j from o where name = 'two'), '{34000}', '{1773}'), 'false 28333', 'nor one of 340.00 at the reduced rate');
select throws_ok($$ update public.purchase_order_lines set price_gross = false where order_id = (select (j ->> 'id')::uuid from o where name = 'two') $$,
  'DKG32', null, 'the choice of a sent order does not change');

-- odd amounts and quantities: the amounts are those of an invoice line
insert into o select 'odd', pg_temp.lines(jsonb_build_array(pg_temp.line('Oil', 1.333, 999, '{"vat_rate_percent": 5.5, "price_gross": true}'),
  pg_temp.line('Rice', 7, 333, '{"vat_rate_percent": 20}')));
select is((select string_agg((l ->> 'net_cents') || ' ' || (l ->> 'gross_cents'), ', ') from o, jsonb_array_elements(j -> 'lines') l where name = 'odd'),
  (select string_agg((c #>> '{amounts,net_minor}') || ' ' || (c #>> '{amounts,gross_minor}'), ', ') from (values ('gross', '1.333', '9.99', 5.5), ('net', '7', '3.33', 20)) v(b, q, p, r)
    cross join lateral (select public.standalone_invoice_line_v1(jsonb_build_object('line_id', gen_random_uuid(), 'sells', 'service', 'description', '-', 'supply', 'general', 'quantity', q, 'unit_price', p, 'basis', b, 'base_quantity', '1',
      'unit', '{"code": "-", "label": "-"}'::jsonb), 1, 'EUR', r, '', pg_temp.today()) #> '{line,commercial}' c) x), 'each line comes to what an invoice line does');

-- a part arrives and the rest is closed
insert into o select 'part', pg_temp.arrived(pg_temp.lines(jsonb_build_array(pg_temp.line('Lamp', 5, 1999, '{"vat_rate_percent": 20, "price_gross": true}'))), 3);
select lives_ok($$ select pg_temp.as_user('a1', format('select public.close_purchase_order_rest_v1(%L, %L, %s, %L, %L)', pg_temp.u('b1'), j ->> 'id', j ->> 'revision', 'Sold out', gen_random_uuid()))
  from o where name = 'part' $$, 'the rest is closed');
select is(pg_temp.bill((select j from o where name = 'part'), '{5997}', '{1000}'), 'true 4998', 'the bill of the three that came agrees');

-- a price before VAT, and an order with both
insert into o select 'old', pg_temp.arrived(pg_temp.lines(jsonb_build_array(pg_temp.line('Cup', 2, 17000, '{"vat_rate_percent": 20}'))), 2);
select is((select j #>> '{lines,0,price_gross}' from o where name = 'old'), 'false', 'a line without the key has a price before VAT');
select is(pg_temp.bill((select j from o where name = 'old'), '{40800}', '{6800}'), 'true 34000', 'its bill agrees before VAT');
select is(pg_temp.bill((select j from o where name = 'old'), '{40800}', '{0}'), 'false 34000', 'and not by the amount with VAT');
select throws_ok($$ select pg_temp.lines(jsonb_build_array(pg_temp.line('Cup', 2, 17000, '{"price_gross": true}'))) $$, 'DKG11', null, 'a line without a rate has no VAT in its price');
select is((select j #>> '{lines,0,net_cents}' from (select pg_temp.lines(jsonb_build_array(pg_temp.line('Cup', 2, 17000, '{}'))) j) x), '34000', 'a line without a rate is asked before VAT');
select is((select count(*) from public.purchase_order_lines where price_gross and vat_rate_percent is null), 0::bigint, 'no line has VAT in its price without a rate');

-- the export of the business, and its copy on the way to another server
select ok((select exists (select from jsonb_array_elements(e -> 'rows') r, jsonb_array_elements_text(e -> 'columns') with ordinality c (name, at)
    where c.name = 'price_gross' and r -> (c.at::int - 1) = 'true')
  from jsonb_array_elements(pg_temp.as_user('a1', format('select public.export_workspace_records(%L)', pg_temp.u('b1')))) e where e ->> 'table' = 'purchase_order_lines'),
  'the export of the business says which prices have the VAT in them');
-- the copy and the move ask the catalogue for the columns of a table that travels, and leave out one the server works out itself
select is((select jsonb_build_array(pg_catalog.format_type(a.atttypid, a.atttypmod), a.attnotnull, a.attgenerated <> '') from pg_catalog.pg_attribute a
    where a.attrelid = 'public.purchase_order_lines'::regclass and a.attname = 'price_gross' and not a.attisdropped), '["boolean", true, false]'::jsonb,
  'the copy and the move of a business take the choice along');

select * from finish();
rollback;
