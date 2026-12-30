-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The example a form shows before an item is saved is the real purchase and the real sale: the same goods
-- arrive and leave in earnest, at the prices an invoice line gets, and stock and amounts are compared. Then who may ask, the money only the finances see, the
-- hints, and what a draft that cannot be read answers. Rolled back.
begin;
select plan(38);
create or replace function pg_temp.u(n int) returns uuid language sql immutable strict as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.loc(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and (code = p_kind or kind = p_kind) order by (code = p_kind) desc, created_datetime limit 1
$f$;
create or replace function pg_temp.mv(p_req int, p_lines text) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(p_req), p_lines, 'receipt'))
$f$;
-- the draft a form would send of the stored item p_item, in the size p_variant
create or replace function pg_temp.form(p_item int, p_buy text default null, p_variant int default null) returns jsonb language sql as $f$
  select jsonb_build_object('item_id', s.id, 'inventory_unit', s.inventory_unit, 'stockable', s.stockable, 'sold', s.sellable, 'bought', true,
    'price_cents', s.price_cents, 'purchase_unit', p_buy, 'vat_rate_id', (select r.id from public.vat_rates r where r.workspace_id = s.workspace_id),
    'units', (select jsonb_agg(jsonb_build_object('unit', i.unit, 'factor_num', i.factor_num, 'factor_den', i.factor_den, 'price_cents', i.price_cents) order by i.unit collate "C")
                from public.item_units i where i.item_id = s.id),
    'variant', (select jsonb_build_object('price_cents', v.price_cents) from public.item_variants v where v.id = pg_temp.u(p_variant)))
    from public.services s where s.id = pg_temp.u(p_item)
$f$;
create or replace function pg_temp.example(p_draft jsonb, p_user int default 1, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.item_example_v1(%L, %L::jsonb)::text', pg_temp.u(p_ws), p_draft))
$f$;
-- its lines as "stock amount", one after the other
create or replace function pg_temp.said(p text) returns text language sql immutable as $f$
  select case when p like '{%' then (select string_agg((l.e ->> 'stock') || coalesce(' ' || (l.e ->> 'amount_minor'), ''), ', ' order by l.o)
    from jsonb_array_elements(p::jsonb -> 'lines') with ordinality l (e, o)) else p end
$f$;
-- the same in earnest: p_quantity of p_buy arrive, then one of each of p_units leaves for a customer on an invoice, at the price an invoice line gets
create or replace function pg_temp.real(p_item int, p_quantity text, p_buy text, p_units text[], p_variant int default null) returns text language plpgsql as $f$
declare
  v_size text := case when p_variant is null then '' else format(', "variant_id": "%s"', pg_temp.u(p_variant)) end;
  v_all text;
  v_got text;
  v_base int := 5000 + (p_item - 300) * 100 + coalesce(p_variant - 600, 0) * 20;
begin
  v_got := pg_temp.mv(v_base, format('[{"item_id": "%s", "quantity": "%s", "unit": "%s", "from": "%s", "to": "%s"%s}]',
    pg_temp.u(p_item), p_quantity, p_buy, pg_temp.loc('supplier'), pg_temp.loc('MAIN'), v_size));
  if v_got like 'ERR%' then return v_got; end if;
  v_all := pg_temp.held(p_item, p_variant);
  for i in 1 .. array_length(p_units, 1) loop
    v_got := pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L, null, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(v_base + i),
      format('[{"item_id": "%s", "quantity": "1", "unit": "%s", "from": "%s", "to": "%s"%s}]', pg_temp.u(p_item), p_units[i], pg_temp.loc('MAIN'), pg_temp.loc('customer'), v_size), 'sale',
      jsonb_build_object('invoice_id', (select n.id from public.invoices n where n.workspace_id = pg_temp.u(101)))));
    if v_got like 'ERR%' then return v_got; end if;
    v_all := v_all || ', ' || pg_temp.held(p_item, p_variant) || ' ' || trim_scale(100 * (public.document_line_price(pg_temp.u(101), null, pg_temp.u(p_item),
      pg_temp.u(p_variant), p_units[i], public.workspace_today(pg_temp.u(101)), 'EUR') ->> 'unit_price')::numeric)::text;
  end loop;
  return v_all;
end
$f$;
-- what the business holds of an item, exactly
create or replace function pg_temp.held(p_item int, p_variant int default null) returns text language sql as $f$
  select trim_scale(coalesce(sum(b.quantity), 0))::text from public.stock_balances b
   where b.item_id = pg_temp.u(p_item) and b.variant_id is not distinct from pg_temp.u(p_variant) and b.location_id = pg_temp.loc('MAIN')
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'example-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 4) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Example', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockLots": true, "promotions": true, "itemCompositions": true}', '{}'),
  (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'not_subject', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "counterReceipts": true, "stockManagement": true, "stockLots": true, "promotions": true, "itemCompositions": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active'), (pg_temp.u(204), pg_temp.u(101), pg_temp.u(4), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.setting_values (scope, workspace_id, key, value) values ('workspace', pg_temp.u(101), 'counter.fiscal_obligation', '"none"'::jsonb);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den)
select pg_temp.u(101), c, c, 'package', 1, 1 from unnest(array['bottle', 'box', 'pack', 'tray', 'piece', 'pair', 'roll', 'carton']) c
union all select pg_temp.u(102), 'bottle', 'bottle', 'package', 1, 1 on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, active, stockable, sellable, inventory_unit) values
  (pg_temp.u(301), pg_temp.u(101), 'Water', 200, true, true, true, 'bottle'), (pg_temp.u(302), pg_temp.u(101), 'Shirt', 1999, true, true, true, 'piece'),
  (pg_temp.u(303), pg_temp.u(101), 'Paper', 1000, true, true, true, 'roll'), (pg_temp.u(304), pg_temp.u(101), 'Basket', 2500, true, true, true, 'piece'),
  (pg_temp.u(305), pg_temp.u(101), 'Advice', 9000, true, false, true, 'piece');
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, price_cents) values
  (pg_temp.u(101), pg_temp.u(301), 'box', 12, 1, null), (pg_temp.u(101), pg_temp.u(301), 'pack', 6, 1, 1050), (pg_temp.u(101), pg_temp.u(301), 'tray', 4, 1, null),
  (pg_temp.u(101), pg_temp.u(302), 'pair', 2, 1, 3500), (pg_temp.u(101), pg_temp.u(303), 'carton', 1, 3, null);
insert into public.item_variants (id, workspace_id, item_id, canonical, price_cents) values
  (pg_temp.u(601), pg_temp.u(101), pg_temp.u(302), 'size:s', null), (pg_temp.u(602), pg_temp.u(101), pg_temp.u(302), 'size:xl', 2499);

insert into public.invoices (workspace_id, member_id, issuer_member_id, number, title, lines, total_cents, currency, member_name, workspace_name, issuer_name, signature)
values (pg_temp.u(101), pg_temp.u(203), pg_temp.u(201), 'EX-1', 'Goods', '[]', 0, 'EUR', 'A customer', 'Example', 'Owner', 'x');

select is(pg_temp.said(pg_temp.example(pg_temp.form(301, 'box'))), '24, 23 200, 17 1050, 13 800',
  'two boxes of 12, one bottle, one pack with its own price, one without');
select is(pg_temp.said(pg_temp.example(pg_temp.form(301, 'box'))), pg_temp.real(301, '2', 'box', array['bottle', 'pack', 'tray']),
  'the example and the real purchase and sale give the same stock and the same amounts');
select is(pg_temp.said(pg_temp.example(pg_temp.form(302, null, 601))), pg_temp.real(302, '10', 'piece', array['piece', 'pair'], 601),
  'a size without a price of its own costs what the item costs');
select is(pg_temp.said(pg_temp.example(pg_temp.form(302, null, 602))), pg_temp.real(302, '10', 'piece', array['piece', 'pair'], 602),
  'a size with its own price has no other price for a pack either');
select is(pg_temp.said(pg_temp.example(pg_temp.form(303))), pg_temp.real(303, '10', 'roll', array['roll', 'carton']), 'a third of a unit');
select is(pg_temp.example(pg_temp.form(303))::jsonb -> 'hints', '[{"code": "remainder", "unit": "carton", "num": 1, "den": 3}]'::jsonb,
  'a factor that leaves a remainder is said with its numbers');
select is(pg_temp.said(pg_temp.example(pg_temp.form(305))), null, 'what is not kept in stock has no stock to say');
select is(pg_temp.example(pg_temp.form(305))::jsonb -> 'lines', '[{"kind": "sold", "quantity": "1", "unit": "piece", "amount_minor": 9000}]'::jsonb, 'only its money');

-- made of others: three rolls with a tenth lost, and two bottles
select is(pg_temp.example(pg_temp.form(304) || jsonb_build_object('components', jsonb_build_array(
    jsonb_build_object('item_id', pg_temp.u(303), 'unit', 'carton', 'quantity', '3', 'waste_percent', '10'),
    jsonb_build_object('item_id', pg_temp.u(301), 'unit', 'bottle', 'quantity', '2'))))::jsonb -> 'parts',
  '[{"name": "Paper", "quantity": "1.1", "unit": "roll"}, {"name": "Water", "quantity": "2", "unit": "bottle"}]'::jsonb,
  'an item made of others says what leaves the stock');
insert into public.item_compositions (id, workspace_id, item_id, revision, valid_from) values (pg_temp.u(701), pg_temp.u(101), pg_temp.u(304), 1, '2020-01-01');
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, quantity, unit, waste_percent) values
  (pg_temp.u(101), pg_temp.u(701), 1, pg_temp.u(303), 3, 'carton', 10), (pg_temp.u(101), pg_temp.u(701), 2, pg_temp.u(301), 2, 'bottle', 0);
select is((select string_agg(trim_scale(c.quantity)::text, ', ' order by c.item_id desc) from public.sold_components(pg_temp.u(304), null, 'piece', 1, public.workspace_today(pg_temp.u(101))) c),
  '1.1, 2', 'and the real sale takes the same');

-- a stored item with no pack of its own: its group says that it is bought in boxes of 12 and sold in packs of 6 at 10.50
insert into public.item_groups (id, workspace_id, name, default_purchase_unit, default_purchase_factor_num, default_purchase_factor_den,
    default_sale_unit, default_sale_factor_num, default_sale_factor_den, default_sale_price_cents)
values (pg_temp.u(412), pg_temp.u(101), 'Drinks', 'box', 12, 1, 'pack', 6, 1, 1050);
insert into public.services (id, workspace_id, name, price_cents, active, stockable, sellable, inventory_unit, group_id) values
  (pg_temp.u(306), pg_temp.u(101), 'Juice', 200, true, true, true, 'bottle', pg_temp.u(412)), (pg_temp.u(307), pg_temp.u(101), 'Loose', 200, true, true, true, 'bottle', null);
select is(pg_temp.said(pg_temp.example(pg_temp.form(306) || jsonb_build_object('group_id', pg_temp.u(412)))), '24, 23 200, 17 1050',
  'the pack an item is sold in by its group is one of its packs');
select is(pg_temp.said(pg_temp.example(pg_temp.form(306) || jsonb_build_object('group_id', pg_temp.u(412)))), pg_temp.real(306, '2', 'box', array['bottle', 'pack']),
  'and the real purchase and sale give the same');
select is(pg_temp.said(pg_temp.example(pg_temp.form(307) || jsonb_build_object('group_id', pg_temp.u(412)))), '24, 23 200, 17 1050',
  'a group that is only chosen in the form counts the same');
select is(pg_temp.said(pg_temp.example(pg_temp.form(306) || jsonb_build_object('group_id', pg_temp.u(412),
    'units', '[{"unit": "pack", "factor_num": 4, "factor_den": 1, "price_cents": 700}]'::jsonb))), '24, 23 200, 19 700',
  'a pack of its own counts before that of the group, and stands there once');

-- the money before VAT, and who sees it: a box of 12 is bought for 18.00
select is((select string_agg(l.e ->> 'earned_minor', ', ' order by l.o) from jsonb_array_elements(pg_temp.example(pg_temp.form(301, 'box')
    || '{"cost": {"minor": 1800, "num": 12, "den": 1}}')::jsonb -> 'lines') with ordinality l (e, o)), '17, -25, 67',
  'earned is the price before VAT less the buying price');
select is(pg_temp.example(pg_temp.form(301, 'box') || '{"cost": {"minor": 1800, "num": 12, "den": 1}}')::jsonb -> 'hints',
  '[{"code": "under_cost", "unit": "pack", "amount_minor": 875, "other_minor": 900}]'::jsonb, 'a price under the buying price is a hint');
update public.workspaces set role_permissions = '{"member": ["manageStock"]}' where id = pg_temp.u(101);
select ok(pg_temp.example(pg_temp.form(301, 'box') || '{"cost": {"minor": 1800, "num": 12, "den": 1}}', 3) !~ 'earned|under_cost|ERR',
  'without the right to the finances neither stands there, and nothing says so');
update public.workspaces set role_permissions = '{}' where id = pg_temp.u(101);
select is(array[pg_temp.example(pg_temp.form(301), 4), pg_temp.example(pg_temp.form(301), 2)], array['ERR DKN01 ', 'ERR DKN01 '],
  'who may not save the form, and who is of another business, may not ask');
select is(pg_temp.example(pg_temp.form(301), 2, 102), 'ERR DKG04 ', 'an item of another business is none');

select is(pg_temp.example('{"inventory_unit": "bottle", "stockable": true, "sold": true, "price_cents": "2,x", "units": [{"unit": "box", "factor_num": 0, "factor_den": 1}]}')::jsonb,
  '{"unreadable": ["price", "units[0].factor_num"], "lines": [], "hints": [], "parts": []}'::jsonb, 'what cannot be read is named, never a zero');
select is(pg_temp.example('{"inventory_unit": "bottle", "stockable": true, "sold": true, "price_cents": 100, "units": [{"unit": "pack", "factor_num": 6, "factor_den": 1, "price_cents": 700}]}')::jsonb -> 'hints',
  '[{"code": "pack_dearer", "unit": "pack", "amount_minor": 700, "other_minor": 600}]'::jsonb, 'a pack that costs more than its pieces is a hint');
-- a business without VAT: nothing is taken off the price
select is(pg_temp.example('{"inventory_unit": "bottle", "stockable": true, "sold": true, "price_cents": 200, "cost": {"minor": 1800, "num": 12, "den": 1}}', 2, 102)::jsonb #>> '{lines,1,earned_minor}',
  '50', 'a business without VAT earns the whole price less what it paid');

-- another business, with an item, a size, a group, a unit and a rate of its own, and names nobody else may read
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(802), pg_temp.u(102), 'Theirs', 7, 'S', true, 'standard');
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den)
select pg_temp.u(102), c, c, 'package', 1, 1 from unnest(array['bottle', 'box', 'crate']) c on conflict do nothing;
insert into public.unit_conversions (workspace_id, from_unit, to_unit, factor_num, factor_den) values (pg_temp.u(102), 'crate', 'bottle', 24, 1);
insert into public.services (id, workspace_id, name, price_cents, active, stockable, sellable, inventory_unit) values
  (pg_temp.u(401), pg_temp.u(102), 'Theirs', 4321, true, true, true, 'bottle');
insert into public.item_variants (id, workspace_id, item_id, canonical, price_cents) values (pg_temp.u(611), pg_temp.u(102), pg_temp.u(401), 'size:theirs', 4321);
insert into public.item_groups (id, workspace_id, name, default_purchase_unit, default_purchase_factor_num, default_purchase_factor_den)
values (pg_temp.u(411), pg_temp.u(102), 'Theirs', 'crate', 24, 1);
-- one component of a draft: p_unit of the item p_item in the size p_variant
create or replace function pg_temp.part(p_item text, p_variant text default null, p_unit text default 'roll') returns jsonb language sql as $f$
  select jsonb_build_object('components', jsonb_build_array(jsonb_build_object('item_id', p_item, 'variant_id', p_variant, 'unit', p_unit, 'quantity', '1')))
$f$;
-- the whole answer is compared, so that nothing of the other business can stand beside the field
select is(pg_temp.example(pg_temp.form(301) || c.patch), case when c.field is null then 'ERR DKG04 '
    else jsonb_build_object('unreadable', jsonb_build_array(c.field), 'lines', '[]'::jsonb, 'hints', '[]'::jsonb, 'parts', '[]'::jsonb)::text end, c.what)
  from (values
    (1, 'the example takes no item of another business', null, jsonb_build_object('item_id', pg_temp.u(401))),
    (2, 'and no id that is none', null, '{"item_id": "x"}'::jsonb),
    (3, 'the example takes only a size of the item itself', 'variant', jsonb_build_object('variant', jsonb_build_object('id', pg_temp.u(611)))),
    (4, 'and not one of another item here', 'variant', jsonb_build_object('variant', jsonb_build_object('id', pg_temp.u(601)))),
    (5, 'the example takes only a group of the business', 'group_id', jsonb_build_object('group_id', pg_temp.u(411))),
    (6, 'the example takes only a VAT rate of the business', 'vat_rate_id', jsonb_build_object('vat_rate_id', pg_temp.u(802))),
    (7, 'a unit it is bought in is one of the business', 'purchase_unit', '{"purchase_unit": "crate"}'::jsonb),
    (8, 'a unit it is counted in is one of the business', 'inventory_unit', '{"inventory_unit": "crate", "units": []}'::jsonb),
    (9, 'a pack is a unit of the business', 'units[0].unit', '{"units": [{"unit": "crate", "factor_num": 24, "factor_den": 1}]}'::jsonb),
    (10, 'a component is an item of the business', 'components[0]', pg_temp.part(pg_temp.u(401)::text, null, 'bottle')),
    (11, 'a component is an item at all', 'components[0]', pg_temp.part('x')),
    (12, 'a component takes no size of another business', 'components[0]', pg_temp.part(pg_temp.u(303)::text, pg_temp.u(611)::text)),
    (13, 'a component takes only sizes of the item itself', 'components[0]', pg_temp.part(pg_temp.u(303)::text, pg_temp.u(601)::text)),
    (14, 'a size of a component that is no id is not looked up', 'components[0]', pg_temp.part(pg_temp.u(303)::text, 'x')),
    (15, 'a component comes in a unit the business can convert', 'components[0]', pg_temp.part(pg_temp.u(303)::text, null, 'crate'))) c (n, what, field, patch)
 order by c.n;
select is(pg_temp.example(pg_temp.form(301) || pg_temp.part(pg_temp.u(302)::text, pg_temp.u(601)::text, 'pair'))::jsonb #>> '{parts,0,quantity}', '2',
  'a size of the component itself is taken');
select * from finish();
rollback;
