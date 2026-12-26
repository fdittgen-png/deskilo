-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4539: a controlled field holds a value of its reference whatever writes it. This file is the commands' door: every command
-- that writes a category, a till category, a unit, a VAT rate or a time zone is given an unknown value, a retired one and another
-- business's, and each refuses with the code of the field, the code the other doors give (637 the direct writes). A command that
-- takes the value without refusing, or refuses with another code, fails the matrix. Rolled back.
begin;
select plan(56);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004539' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]; the SQLSTATE of its refusal, or 'written' when it was not refused
create function pg_temp.door(n int, p_sql text) returns text language plpgsql as $f$
declare v text := 'written';
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
  exception when others then
    v := sqlstate;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- the item [p_item]'s revision, read when the command runs
create function pg_temp.rev(p_item int) returns text language sql as $f$
  select format('(select stock_revision from public.services where id = %L)', pg_temp.u(p_item))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'doors4539-cmd@example.test', '', now(), now(), now());
-- the owner of A also owns B: even who may read B's records cannot give them to A
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, feature_flags) values
  (pg_temp.u(101), 'Doors 4539 A', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1),
   '{"invoicing": true, "billingCustomers": true, "services": true, "serviceCategories": true, "stockManagement": true, "unitsOfMeasure": true, "tillCategories": true, "stockItemGroups": true, "supplyExpenses": true, "bankImport": true, "multiSite": true}'),
  (pg_temp.u(102), 'Doors 4539 B', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1),
   '{"invoicing": true, "billingCustomers": true, "services": true, "serviceCategories": true, "stockManagement": true, "unitsOfMeasure": true, "tillCategories": true, "stockItemGroups": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(1), true, true, 'active', '2026-01-01');

-- each reference: a live value of A, a retired one of A, a live one of B
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'crate', 'Crate', 'count', 1, 1),
  (pg_temp.u(101), 'oldbox', 'Old box', 'count', 1, 1),
  (pg_temp.u(102), 'bcase', 'B case', 'count', 1, 1);
update public.workspace_units set archived = true where workspace_id = pg_temp.u(101) and code = 'oldbox';
insert into public.service_categories (id, workspace_id, code, label, sort_order, retired_at) values
  (pg_temp.u(401), pg_temp.u(101), 'massages', 'Massages', 10, null),
  (pg_temp.u(402), pg_temp.u(101), 'oldcat', 'Old cat', 20, now()),
  (pg_temp.u(403), pg_temp.u(102), 'elsewhere', 'Elsewhere', 10, null);
insert into public.till_categories (workspace_id, code, name, archived) values
  (pg_temp.u(101), 'drinks', 'Drinks', false),
  (pg_temp.u(101), 'gone', 'Gone', true),
  (pg_temp.u(102), 'pastries', 'Pastries', false);
insert into public.vat_rates (id, workspace_id, label, percent, active) values
  (pg_temp.u(501), pg_temp.u(101), 'Std 20', 20, true),
  (pg_temp.u(502), pg_temp.u(101), 'Old 10', 10, false),
  (pg_temp.u(503), pg_temp.u(102), 'B 20', 20, true);
-- a stocked item, a service, a group
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking) values
  (pg_temp.u(301), pg_temp.u(101), 'Mugs', 500, true, 'piece', true, 'none'),
  (pg_temp.u(302), pg_temp.u(101), 'Coaching', 5000, true, 'piece', false, 'none');
insert into public.item_groups (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'Drinks');
-- a supplier and a billing customer, for the country and currency cells (1041)
insert into public.suppliers (id, workspace_id, supplier_number, name, country_code) values (pg_temp.u(802), pg_temp.u(101), 'S-1', 'Mills', 'FR');
insert into public.members (id, workspace_id, status) values (pg_temp.u(803), pg_temp.u(101), 'customer');
insert into public.billing_parties (member_id, workspace_id, company, country_code) values (pg_temp.u(803), pg_temp.u(101), 'Client SA', 'FR');

-- the code each field refuses with, at every door
create temp table field_code (field text primary key, code text not null);
insert into field_code values
  ('category', 'DKX04'), ('till category', 'DKG04'), ('unit', 'DKG11'), ('VAT rate', 'DKG11'), ('time zone', 'P0001'),
  ('country', 'DKX08'), ('currency', 'DKX08'), ('language', 'DKX08'), ('price currency', 'DKG11');

-- the bad values: [case] -> the value of each reference
create temp table bad (kase text, n int, category uuid, till text, unit text, vat uuid);
insert into bad values
  ('unknown', 1, gen_random_uuid(), 'nowhere', 'nowhere', gen_random_uuid()),
  ('retired', 2, pg_temp.u(402), 'gone', 'oldbox', pg_temp.u(502)),
  ('another business''s', 3, pg_temp.u(403), 'pastries', 'bcase', pg_temp.u(503));

-- the matrix: field, command, case, and what the command answered
create temp table matrix (n serial, field text, door text, kase text, got text);

-- country, currency and language (1041): a value of the right shape that its reference does not hold, through each command that writes it
insert into matrix (field, door, kase, got)
select m.field, m.door, 'unknown', pg_temp.door(1, m.sql) from (values
  (1, 'country', 'save_workspace_settings country_code', format('select public.save_workspace_settings(%L, (select modified_datetime from public.workspaces where id = %L), %L::jsonb)', pg_temp.u(101), pg_temp.u(101), '{"country_code": "QQ"}')),
  (2, 'currency', 'save_workspace_settings currency_code', format('select public.save_workspace_settings(%L, (select modified_datetime from public.workspaces where id = %L), %L::jsonb)', pg_temp.u(101), pg_temp.u(101), '{"currency_code": "QQQ"}')),
  (3, 'language', 'save_workspace_settings default_locale', format('select public.save_workspace_settings(%L, (select modified_datetime from public.workspaces where id = %L), %L::jsonb)', pg_temp.u(101), pg_temp.u(101), '{"default_locale": "pt"}')),
  (4, 'country', 'upsert_site', format('select public.upsert_site(%L, null, ''Annex'', '''', '''', '''', ''QQ'', '''')', pg_temp.u(101))),
  (5, 'country', 'save_supplier', format('select public.save_supplier(%L, null, ''Mills two'', '''', '''', '''', '''', '''', ''QQ'', '''', ''S-9'')', pg_temp.u(101))),
  (6, 'country', 'billing_customer_create_v1', format('select public.billing_customer_create_v1(%L, %L::jsonb)', pg_temp.u(101), '{"company": "New client", "country_code": "QQ"}')),
  (7, 'country', 'billing_party_save_v1', format('select public.billing_party_save_v1(%L, %L, %L::jsonb)', pg_temp.u(101), pg_temp.u(803), '{"company": "Client SA", "country_code": "QQ"}')),
  (8, 'currency', 'save_bank_account_v1', format('select public.save_bank_account_v1(%L, null, ''Second account'', null, ''{}'', ''{}'', ''QQQ'', null)', pg_temp.u(101))),
  (9, 'price currency', 'save_supplier_item_mapping_v1', format('select public.save_supplier_item_mapping_v1(%L, null, null, gen_random_uuid(), %L::jsonb)', pg_temp.u(101),
     json_build_object('supplier_id', pg_temp.u(802), 'item_id', pg_temp.u(301), 'article_ref', 'A-9', 'price_currency', 'QQQ', 'net_price_cents', 100)::text))
) m(o, field, door, sql) order by m.o;

-- category: create_service_v1
insert into matrix (field, door, kase, got)
select 'category', 'create_service_v1', b.kase, pg_temp.door(1, format('select public.create_service_v1(%L, gen_random_uuid(), %L::jsonb)',
  pg_temp.u(101), jsonb_build_object('name', 'Massage ' || b.n, 'category_id', b.category))) from bad b order by b.n;

-- till category: an item's own (item_override_save_v1), a group's (item_group_save_v1)
insert into matrix (field, door, kase, got)
select 'till category', 'item_override_save_v1', b.kase, pg_temp.door(1, format('select public.item_override_save_v1(%L, gen_random_uuid(), %L, %s, ''till_category'', ''set'', %L::jsonb)',
  pg_temp.u(101), pg_temp.u(301), pg_temp.rev(301), to_jsonb(b.till))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'till category', 'item_group_save_v1', b.kase, pg_temp.door(1, format('select public.item_group_save_v1(%L, gen_random_uuid(), %L, (select revision from public.item_groups where id = %L), %L::jsonb)',
  pg_temp.u(101), pg_temp.u(601), pg_temp.u(601), jsonb_build_object('parameters', jsonb_build_object('till_category', b.till)))) from bad b order by b.n;

-- unit: an item's packaging units (save_stock_item_v1) and its sale unit (item_units_save_v1)
insert into matrix (field, door, kase, got)
select 'unit', 'save_stock_item_v1 units', b.kase, pg_temp.door(1, format('select public.save_stock_item_v1(%L, %L, %s, gen_random_uuid(), %L::jsonb)',
  pg_temp.u(101), pg_temp.u(301), pg_temp.rev(301), jsonb_build_object('stockable', true, 'purchasable', true, 'sellable', true, 'inventory_unit', 'piece',
    'tracking', 'none', 'shelf_life_days', null, 'units', jsonb_build_array(jsonb_build_object('unit', b.unit, 'factor_num', 6, 'factor_den', 1)), 'codes', '[]'::jsonb)))
  from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'unit', 'item_units_save_v1', b.kase, pg_temp.door(1, format('select public.item_units_save_v1(%L, gen_random_uuid(), %L, %s, %L::jsonb)',
  pg_temp.u(101), pg_temp.u(302), pg_temp.rev(302), jsonb_build_object('sale', jsonb_build_object('unit', b.unit)))) from bad b order by b.n;
-- the inventory unit and an item's or a group's sale unit
insert into matrix (field, door, kase, got)
select 'unit', 'create_stock_item_v1', b.kase, pg_temp.door(1, format('select public.create_stock_item_v1(%L, gen_random_uuid(), %L::jsonb)',
  pg_temp.u(101), jsonb_build_object('name', 'Crates ' || b.n, 'price_cents', 100, 'inventory_unit', b.unit))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'unit', 'save_stock_item_v1 inventory unit', b.kase, pg_temp.door(1, format('select public.save_stock_item_v1(%L, %L, %s, gen_random_uuid(), %L::jsonb)',
  pg_temp.u(101), pg_temp.u(301), pg_temp.rev(301), jsonb_build_object('stockable', true, 'purchasable', true, 'sellable', true, 'inventory_unit', b.unit,
    'tracking', 'none', 'shelf_life_days', null, 'units', '[]'::jsonb, 'codes', '[]'::jsonb))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'unit', 'item_override_save_v1 ' || p.param, b.kase, pg_temp.door(1, format('select public.item_override_save_v1(%L, gen_random_uuid(), %L, %s, %L, ''set'', %L::jsonb)',
  pg_temp.u(101), pg_temp.u(301), pg_temp.rev(301), p.param, to_jsonb(b.unit)))
  from bad b, (values (1, 'inventory_unit'), (2, 'default_sale_unit')) p(o, param) order by p.o, b.n;
insert into matrix (field, door, kase, got)
select 'unit', 'item_group_save_v1 ' || p.param, b.kase, pg_temp.door(1, format('select public.item_group_save_v1(%L, gen_random_uuid(), %L, (select revision from public.item_groups where id = %L), %L::jsonb)',
  pg_temp.u(101), pg_temp.u(601), pg_temp.u(601), jsonb_build_object('parameters', jsonb_build_object(p.param, b.unit))))
  from bad b, (values (1, 'inventory_unit'), (2, 'default_sale_unit')) p(o, param) order by p.o, b.n;

-- VAT rate: a new service, an item's own, a group's
insert into matrix (field, door, kase, got)
select 'VAT rate', 'create_service_v1', b.kase, pg_temp.door(1, format('select public.create_service_v1(%L, gen_random_uuid(), %L::jsonb)',
  pg_temp.u(101), jsonb_build_object('name', 'Taxed ' || b.n, 'vat_rate_id', b.vat))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'VAT rate', 'item_override_save_v1', b.kase, pg_temp.door(1, format('select public.item_override_save_v1(%L, gen_random_uuid(), %L, %s, ''vat_rate_id'', ''set'', %L::jsonb)',
  pg_temp.u(101), pg_temp.u(301), pg_temp.rev(301), to_jsonb(b.vat))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'VAT rate', 'item_group_save_v1', b.kase, pg_temp.door(1, format('select public.item_group_save_v1(%L, gen_random_uuid(), %L, (select revision from public.item_groups where id = %L), %L::jsonb)',
  pg_temp.u(101), pg_temp.u(601), pg_temp.u(601), jsonb_build_object('parameters', jsonb_build_object('vat_rate_id', b.vat)))) from bad b order by b.n;

-- time zone: a zone that does not exist (a time zone is never retired nor a business's own)
insert into matrix (field, door, kase, got)
values ('time zone', 'save_workspace_settings', 'unknown',
  pg_temp.door(1, format('select public.save_workspace_settings(%L, null, %L::jsonb)', pg_temp.u(101), '{"timezone": "Mars/Olympus"}')));

select is(m.got, (select c.code from field_code c where c.field = m.field),
          format('%s, %s, %s value: refused with the code of the field', m.field, m.door, m.kase))
  from (select * from matrix order by n) m;

-- and nothing was written by a refusal
select is((select count(*)::int from public.services where workspace_id = pg_temp.u(101)), 2, 'no item was made by a refused command');
select is((select coalesce(till_category, '') || '|' || coalesce(vat_rate_id::text, '') || '|' || inventory_unit || '|' || coalesce(default_sale_unit, '')
             from public.services where id = pg_temp.u(301)), '||piece|', 'the item holds none of the refused values');
select is((select coalesce(till_category, '') || '|' || coalesce(vat_rate_id::text, '') || '|' || coalesce(inventory_unit, '') || '|' || coalesce(default_sale_unit, '')
             from public.item_groups where id = pg_temp.u(601)), '|||', 'nor does the group');
select is((select timezone from public.workspaces where id = pg_temp.u(101)), 'Europe/Paris', 'and the business keeps its time zone');

select * from finish();
rollback;
