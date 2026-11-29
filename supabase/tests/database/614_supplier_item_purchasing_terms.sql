-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4521 (STK-12, 1007): the supplier-article mapping carries what a purchase needs -- a description, a net price per purchase unit in
-- a currency of the currency reference, a minimum order quantity that is a multiple of the order multiple, and a lead time -- and
-- ONE reader answers the terms of the active mapping of a supplier for an item and a variant: the variant's own mapping before the
-- item's, the preferred article first, nothing for an inactive one or another supplier's, nothing without the right to read or with
-- the stock off. Each refusal names its field and its reason (DKG11). Rolled back.
begin;
select plan(29);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;

create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    case when p_user is null then '' else
    (jsonb_build_object('sub', p_user, 'role', 'authenticated')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text end, true);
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

create or replace function pg_temp.save(p_user int, p_map uuid, p_rev int, p_req int, p_body text, p_ws int default 101)
returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.save_supplier_item_mapping_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), p_map, p_rev, pg_temp.u(p_req), p_body))
$f$;

-- the terms, as a person, for a supplier (number), an item (number) and a variant (uuid or null)
create or replace function pg_temp.terms(p_user int, p_supplier int, p_item int, p_variant uuid default null, p_ws int default 101, p_delegated boolean default false)
returns text language sql as $f$
  select rtrim(pg_temp.run_as(case when p_user is null then null else pg_temp.u(p_user) end,
    format('select public.supplier_item_terms_v1(%L, %L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_supplier), pg_temp.u(p_item), p_variant), p_delegated))
$f$;

grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'terms-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 5) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Terms A', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"stockManagement": true}', '{"member": ["viewStock"]}'),
  (pg_temp.u(102), 'Terms B', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(5), '{"stockManagement": false}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active'),
  (pg_temp.u(204), pg_temp.u(102), pg_temp.u(5), true, true, 'active');
-- the third person is no member of the business
insert into public.services (id, workspace_id, name, price_cents, active, stock, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Shirt', 2500, true, null, 'piece', 'none', true);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'box', 'Box', 'count', 1, 1);
insert into public.suppliers (id, workspace_id, supplier_number, name) values
  (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Textiles Nord'),
  (pg_temp.u(402), pg_temp.u(101), 'S-2', 'Fabrics Sud');
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(301), 'c:red'),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(301), 'c:blue');

-- Writing the six fields.
select is((pg_temp.save(1, null, null, 701, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301",
  "article_ref": "SH-1", "purchase_description": " Cotton shirt, box of 10 ", "net_price_cents": 1850, "price_currency": "CHF",
  "min_order_quantity": 20, "order_multiple": 10, "lead_days": 14}')::jsonb ->> 'revision'), '1', 'a mapping is saved with its six fields');
select set_config('t.m1', (select id::text from public.supplier_item_mappings where article_ref = 'SH-1'), false);
select is((select purchase_description || '|' || net_price_cents || '|' || price_currency || '|' || min_order_quantity || '|' || order_multiple || '|' || lead_days
             from public.supplier_item_mappings where id = current_setting('t.m1')::uuid),
  'Cotton shirt, box of 10|1850|CHF|20|10|14', 'the description is trimmed and every field is stored');

-- The refusals, each with its field and its reason.
select is(pg_temp.save(1, null, null, 702, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "net_price_cents": 100}'),
  'ERR DKG11 {"field": "price_currency", "reason": "price_needs_currency"}', 'a price needs a currency');
select is(pg_temp.save(1, null, null, 703, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "net_price_cents": 100, "price_currency": "QQQ"}'),
  'ERR DKG11 {"field": "price_currency", "reason": "currency_unknown"}', 'a currency outside the reference is refused');
select is(pg_temp.save(1, null, null, 704, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "net_price_cents": -1, "price_currency": "EUR"}'),
  'ERR DKG11 {"field": "net_price_cents", "reason": "out_of_range"}', 'a negative price is refused');
select is(pg_temp.save(1, null, null, 705, format('{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "purchase_description": "%s"}', repeat('x', 201))),
  'ERR DKG11 {"field": "purchase_description", "reason": "out_of_range"}', 'a description over 200 characters is refused');
select is(pg_temp.save(1, null, null, 706, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "min_order_quantity": 0}'),
  'ERR DKG11 {"field": "min_order_quantity", "reason": "out_of_range"}', 'a minimum of zero is refused');
select is(pg_temp.save(1, null, null, 707, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "order_multiple": -3}'),
  'ERR DKG11 {"field": "order_multiple", "reason": "out_of_range"}', 'a negative order multiple is refused');
select is(pg_temp.save(1, null, null, 708, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "min_order_quantity": 10, "order_multiple": 4}'),
  'ERR DKG11 {"field": "min_order_quantity", "reason": "not_a_multiple"}', 'the minimum is a multiple of the order multiple');
select is(pg_temp.save(1, null, null, 709, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "lead_days": 366}'),
  'ERR DKG11 {"field": "lead_days", "reason": "out_of_range"}', 'a lead time above a year is refused');
select is(pg_temp.save(1, null, null, 710, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "lead_days": 1.5}'),
  'ERR DKG11 {"field": "lead_days", "reason": "malformed"}', 'a lead time that is not a whole number is refused');
select is(pg_temp.save(1, null, null, 711, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "article_ref": "SH-2", "net_price_cents": "cheap", "price_currency": "EUR"}'),
  'ERR DKG11 {"field": "net_price_cents", "reason": "malformed"}', 'a price that is not a number is refused, never a raw cast error');
select is((select count(*)::int from public.supplier_item_mappings where article_ref = 'SH-2'), 0, 'a refused save stores nothing');

-- The table says so too, whatever door writes.
select throws_ok($$update public.supplier_item_mappings set net_price_cents = 5, price_currency = null where article_ref = 'SH-1'$$, '23514', null,
  'the table refuses a price without a currency');

-- An update keeps what it does not name; null clears.
select is((pg_temp.save(1, current_setting('t.m1')::uuid, 1, 721, '{"purchase_description": "Cotton shirt"}')::jsonb ->> 'revision'), '2',
  'an update that names one field changes that one');
select is((select net_price_cents || '|' || price_currency || '|' || lead_days from public.supplier_item_mappings where id = current_setting('t.m1')::uuid), '1850|CHF|14',
  'the fields it did not name are kept');
select pg_temp.save(1, current_setting('t.m1')::uuid, 2, 722, '{"lead_days": null, "min_order_quantity": null, "order_multiple": null}');
select is((select lead_days is null and min_order_quantity is null and order_multiple is null from public.supplier_item_mappings where id = current_setting('t.m1')::uuid), true,
  'a null clears a field');

-- The one reader.
select is((pg_temp.terms(1, 401, 301)::jsonb ->> 'net_price_cents') || '|' || (pg_temp.terms(1, 401, 301)::jsonb ->> 'price_currency') || '|' || (pg_temp.terms(1, 401, 301)::jsonb ->> 'purchase_description'),
  '1850|CHF|Cotton shirt', 'the reader answers the terms of the supplier''s mapping');
select pg_temp.save(1, null, null, 731, '{"supplier_id": "00000000-0000-4000-8000-000000000401", "item_id": "00000000-0000-4000-8000-000000000301", "variant_id": "00000000-0000-4000-8000-000000000501",
  "article_ref": "SH-RED", "net_price_cents": 2100, "price_currency": "CHF"}');
select is(pg_temp.terms(1, 401, 301, pg_temp.u(501))::jsonb ->> 'article_ref', 'SH-RED', 'a variant''s own mapping comes before the item''s');
select is(pg_temp.terms(1, 401, 301, pg_temp.u(502))::jsonb ->> 'article_ref', 'SH-1', 'a variant without a mapping of its own reads the item''s');
select is(pg_temp.terms(1, 402, 301), null, 'another supplier''s mapping is not this supplier''s');
select pg_temp.save(1, (select id from public.supplier_item_mappings where article_ref = 'SH-RED'), 1, 732, '{"active": false}');
select is(pg_temp.terms(1, 401, 301, pg_temp.u(501))::jsonb ->> 'article_ref', 'SH-1', 'an inactive mapping is not read');

-- Who reads, and when.
select is(pg_temp.terms(2, 401, 301)::jsonb ->> 'article_ref', 'SH-1', 'someone who may see the stock reads the terms, as the table lets them read the articles');
select is(pg_temp.terms(3, 401, 301), 'ERR DKN01', 'someone who is no member of the business does not');
select is(pg_temp.terms(null, 401, 301), 'ERR DKN01', 'nobody signed out does');
select is(pg_temp.terms(1, 401, 301, null, 101, true), 'ERR DKN01', 'an assistant acting for the person does not');
select is(pg_temp.terms(5, 401, 301, null, 102), null, 'with the stock off the reader answers nothing');
update public.workspaces set role_permissions = '{"member": ["managePurchases"]}' where id = pg_temp.u(101);
select is(pg_temp.terms(2, 401, 301)::jsonb ->> 'article_ref', 'SH-1', 'someone who only places orders reads them too');
update public.workspaces set role_permissions = '{"member": ["viewFinances"]}' where id = pg_temp.u(101);
select is(pg_temp.terms(2, 401, 301), 'ERR DKN01', 'a member with no right to the stock or the orders does not');

select * from finish();
rollback;
