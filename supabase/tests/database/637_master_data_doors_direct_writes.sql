-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4539: a controlled field holds a value of its reference whatever writes it (an item's inventory unit and VAT rate among them, 1040). This file is the direct door: the owner writes the
-- table with the client's rights, past every command, an unknown value, a retired one and another business's; where the table takes
-- such writes each refuses with the code of the field, the code the commands give (636); a table no client writes refuses them all.
-- A write that lands, or a refusal under another code, fails the matrix. Rolled back.
begin;
select plan(72);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004539' || lpad(n::text, 4, '0'))::uuid;
$$;
-- [p_sql] as the user [n]: 'closed' when the table or its row policy refuses the client, the SQLSTATE of any other refusal,
-- 'no row' when the write reached no row, or 'written'
create function pg_temp.door(n int, p_sql text) returns text language plpgsql as $f$
declare v text := 'written'; c int;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql;
    get diagnostics c = row_count;
    if c = 0 then v := 'no row'; end if;
  exception when others then
    v := case when sqlstate = '42501' and sqlerrm ~ '^(permission denied for table|new row violates row-level security policy)' then 'closed'
              else sqlstate end;
  end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
values (pg_temp.u(1), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'doors4539-direct@example.test', '', now(), now(), now());
-- the owner of A also owns B: even who may read B's records cannot give them to A
insert into public.workspaces (id, name, country_code, currency_code, timezone, default_locale, created_by, feature_flags) values
  (pg_temp.u(101), 'Doors 4539 A', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1),
   '{"services": true, "serviceCategories": true, "stockManagement": true, "unitsOfMeasure": true, "tillCategories": true, "stockItemGroups": true}'),
  (pg_temp.u(102), 'Doors 4539 B', 'FR', 'EUR', 'Europe/Paris', 'fr', pg_temp.u(1),
   '{"services": true, "serviceCategories": true, "stockManagement": true, "unitsOfMeasure": true, "tillCategories": true, "stockItemGroups": true}');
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
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking) values
  (pg_temp.u(301), pg_temp.u(101), 'Mugs', 500, true, 'piece', true, 'none');
insert into public.item_groups (id, workspace_id, name) values (pg_temp.u(601), pg_temp.u(101), 'Drinks');

-- the code each field refuses with, at every door; a table no client writes is 'closed'
create temp table field_code (field text primary key, code text not null);
insert into field_code values
  ('category', 'DKX04'), ('till category', 'DKG04'), ('unit', 'DKG11'), ('VAT rate', 'DKG11'), ('time zone', 'P0001'),
  ('country', 'DKX08'), ('currency', 'DKX08'), ('language', 'DKX08');

-- the bad values: [case] -> the value of each reference
create temp table bad (kase text, n int, category uuid, label text, till text, unit text, vat uuid);
insert into bad values
  ('unknown', 1, gen_random_uuid(), 'Nowhere', 'nowhere', 'nowhere', gen_random_uuid()),
  ('retired', 2, pg_temp.u(402), 'Old cat', 'gone', 'oldbox', pg_temp.u(502)),
  ('another business''s', 3, pg_temp.u(403), 'Elsewhere', 'pastries', 'bcase', pg_temp.u(503));

-- the matrix: field, table write, case, what the table answered, and whether the table is closed to clients
create temp table matrix (n serial, field text, door text, kase text, got text, closed boolean not null default false);

-- category: a new item, an item's category by its identity, by its text
insert into matrix (field, door, kase, got)
select 'category', 'insert services.category_id', b.kase, pg_temp.door(1, format('insert into public.services (workspace_id, name, category_id) values (%L, %L, %L)',
  pg_temp.u(101), 'Massage ' || b.n, b.category)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'category', 'update services.category_id', b.kase, pg_temp.door(1, format('update public.services set category_id = %L where id = %L',
  b.category, pg_temp.u(301))) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'category', 'update services.category', b.kase, pg_temp.door(1, format('update public.services set category = %L where id = %L',
  b.label, pg_temp.u(301))) from bad b order by b.n;

-- till category: a new item, an item's
insert into matrix (field, door, kase, got)
select 'till category', 'insert services.till_category', b.kase, pg_temp.door(1, format('insert into public.services (workspace_id, name, till_category) values (%L, %L, %L)',
  pg_temp.u(101), 'Tea ' || b.n, b.till)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'till category', 'update services.till_category', b.kase, pg_temp.door(1, format('update public.services set till_category = %L where id = %L',
  b.till, pg_temp.u(301))) from bad b order by b.n;

-- VAT rate: a new item, an item's, where the rate is unknown, retired or another business's
insert into matrix (field, door, kase, got)
select 'VAT rate', 'insert services.vat_rate_id', b.kase, pg_temp.door(1, format('insert into public.services (workspace_id, name, vat_rate_id) values (%L, %L, %L)',
  pg_temp.u(101), 'Taxed ' || b.n, b.vat)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'VAT rate', 'update services.vat_rate_id', b.kase, pg_temp.door(1, format('update public.services set vat_rate_id = %L where id = %L',
  b.vat, pg_temp.u(301))) from bad b order by b.n;

-- unit: a new item's inventory unit, an item's
insert into matrix (field, door, kase, got)
select 'unit', 'insert services.inventory_unit', b.kase, pg_temp.door(1, format('insert into public.services (workspace_id, name, inventory_unit) values (%L, %L, %L)',
  pg_temp.u(101), 'Counted ' || b.n, b.unit)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'unit', 'update services.inventory_unit', b.kase, pg_temp.door(1, format('update public.services set inventory_unit = %L where id = %L',
  b.unit, pg_temp.u(301))) from bad b order by b.n;

-- unit: an item's sale, purchase and receive unit
insert into matrix (field, door, kase, got)
select 'unit', 'update services.' || c.col, b.kase, pg_temp.door(1, format('update public.services set %I = %L where id = %L',
  c.col, b.unit, pg_temp.u(301))) from bad b, (values (1, 'default_sale_unit'), (2, 'default_purchase_unit'), (3, 'default_receive_unit')) c(o, col)
  order by c.o, b.n;

-- VAT rate: a package's, an accessory's, the subscription's
insert into matrix (field, door, kase, got)
select 'VAT rate', 'insert packages.vat_rate_id', b.kase, pg_temp.door(1, format('insert into public.packages (workspace_id, name, days, price_cents, vat_rate_id) values (%L, %L, 10, 9000, %L)',
  pg_temp.u(101), 'Ten days ' || b.n, b.vat)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'VAT rate', 'insert accessories.vat_rate_id', b.kase, pg_temp.door(1, format('insert into public.accessories (workspace_id, name, vat_rate_id) values (%L, %L, %L)',
  pg_temp.u(101), 'Screen ' || b.n, b.vat)) from bad b order by b.n;
insert into matrix (field, door, kase, got)
select 'VAT rate', 'update workspaces.subscription_vat_rate_id', b.kase, pg_temp.door(1, format('update public.workspaces set subscription_vat_rate_id = %L where id = %L',
  b.vat, pg_temp.u(101))) from bad b order by b.n;

-- time zone: a zone that does not exist
insert into matrix (field, door, kase, got)
values ('time zone', 'update workspaces.timezone', 'unknown',
  pg_temp.door(1, format('update public.workspaces set timezone = ''Mars/Olympus'' where id = %L', pg_temp.u(101))));

-- country, currency and language (1041): a value of the right shape that its reference does not hold
insert into public.sites (id, workspace_id, name, country_code) values (pg_temp.u(801), pg_temp.u(101), 'Main site', 'FR');
insert into public.suppliers (id, workspace_id, supplier_number, name, country_code, order_currency) values (pg_temp.u(802), pg_temp.u(101), 'S-1', 'Mills', 'FR', 'EUR');
insert into public.members (id, workspace_id, status) values (pg_temp.u(803), pg_temp.u(101), 'customer');
insert into public.billing_parties (member_id, workspace_id, company, country_code) values (pg_temp.u(803), pg_temp.u(101), 'Client SA', 'FR');
insert into public.bank_accounts (id, workspace_id, name, currency) values (pg_temp.u(804), pg_temp.u(101), 'Main account', 'EUR');
insert into public.supplier_item_mappings (id, workspace_id, supplier_id, item_id, article_ref) values (pg_temp.u(805), pg_temp.u(101), pg_temp.u(802), pg_temp.u(301), 'A-1');
-- the business's own row takes a direct write; a site, a supplier, a billing customer, a bank account and a supplier's article do not
-- (their doors are the commands, 636, and the import, 638)
insert into matrix (field, door, kase, got, closed)
select m.field, m.door, 'unknown', pg_temp.door(1, m.sql), m.o > 3 from (values
  (1, 'country', 'update workspaces.country_code', format('update public.workspaces set country_code = ''QQ'' where id = %L', pg_temp.u(101))),
  (2, 'currency', 'update workspaces.currency_code', format('update public.workspaces set currency_code = ''QQQ'' where id = %L', pg_temp.u(101))),
  (3, 'language', 'update workspaces.default_locale', format('update public.workspaces set default_locale = ''pt'' where id = %L', pg_temp.u(101))),
  (4, 'country', 'update sites.country_code', format('update public.sites set country_code = ''QQ'' where id = %L', pg_temp.u(801))),
  (5, 'country', 'update suppliers.country_code', format('update public.suppliers set country_code = ''QQ'' where id = %L', pg_temp.u(802))),
  (6, 'currency', 'update suppliers.order_currency', format('update public.suppliers set order_currency = ''QQQ'' where id = %L', pg_temp.u(802))),
  (7, 'country', 'update billing_parties.country_code', format('update public.billing_parties set country_code = ''QQ'' where member_id = %L', pg_temp.u(803))),
  (8, 'currency', 'update bank_accounts.currency', format('update public.bank_accounts set currency = ''QQQ'' where id = %L', pg_temp.u(804))),
  (9, 'currency', 'update supplier_item_mappings.price_currency', format('update public.supplier_item_mappings set price_currency = ''QQQ'' where id = %L', pg_temp.u(805)))
) m(o, field, door, sql) order by m.o;

-- the tables no client writes: an item's units, a group, and the references themselves
insert into matrix (field, door, kase, got, closed)
select 'unit', 'insert item_units', b.kase, pg_temp.door(1, format('insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values (%L, %L, %L, 6, 1)',
  pg_temp.u(101), pg_temp.u(301), b.unit)), true from bad b order by b.n;
insert into matrix (field, door, kase, got, closed)
select 'till category', 'update item_groups', b.kase, pg_temp.door(1, format('update public.item_groups set till_category = %L, inventory_unit = %L, vat_rate_id = %L where id = %L',
  b.till, b.unit, b.vat, pg_temp.u(601))), true from bad b order by b.n;
insert into matrix (field, door, kase, got, closed) values
  ('unit', 'insert workspace_units', 'new', pg_temp.door(1, format('insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (%L, ''tray'', ''Tray'', ''count'', 1, 1)', pg_temp.u(101))), true),
  ('category', 'insert service_categories', 'new', pg_temp.door(1, format('insert into public.service_categories (workspace_id, code, label) values (%L, ''rooms'', ''Rooms'')', pg_temp.u(101))), true),
  ('till category', 'insert till_categories', 'new', pg_temp.door(1, format('insert into public.till_categories (workspace_id, code, name) values (%L, ''snacks'', ''Snacks'')', pg_temp.u(101))), true),
  ('VAT rate', 'insert vat_rates', 'new', pg_temp.door(1, format('insert into public.vat_rates (workspace_id, label, percent) values (%L, ''Mine 7'', 7)', pg_temp.u(101))), true);

select is(m.got, case when m.closed then 'closed' else (select c.code from field_code c where c.field = m.field) end,
          format('%s, %s, %s value: %s', m.field, m.door, m.kase,
                 case when m.closed then 'no client writes the table' else 'refused with the code of the field' end))
  from (select * from matrix order by n) m;

-- and nothing was written by a refusal
select is((select count(*)::int from public.services where workspace_id = pg_temp.u(101)), 1, 'no item was made by a refused write');
select is((select coalesce(category_id::text, '') || '|' || coalesce(till_category, '') || '|' || coalesce(vat_rate_id::text, '')
             from public.services where id = pg_temp.u(301)), '||', 'the item holds none of the refused values');
select is((select timezone from public.workspaces where id = pg_temp.u(101)), 'Europe/Paris', 'and the business keeps its time zone');
select is((select count(*)::int from public.packages where workspace_id = pg_temp.u(101)) + (select count(*)::int from public.accessories where workspace_id = pg_temp.u(101))
          + (select count(*)::int from public.workspaces where id = pg_temp.u(101) and subscription_vat_rate_id is not null), 0,
  'no package, accessory or subscription rate was written by a refusal');

-- what a row already holds stays when its rate is retired or its unit archived later
insert into public.packages (id, workspace_id, name, days, price_cents, vat_rate_id) values (pg_temp.u(701), pg_temp.u(101), 'Month', 20, 30000, pg_temp.u(501));
update public.services set default_sale_unit = 'crate', vat_rate_id = pg_temp.u(501) where id = pg_temp.u(301);
update public.vat_rates set active = false where id = pg_temp.u(501);
update public.workspace_units set archived = true where workspace_id = pg_temp.u(101) and code = 'crate';
select is(pg_temp.door(1, format('update public.packages set price_cents = 32000 where id = %L', pg_temp.u(701))), 'written',
  'a package keeps the rate it holds once the rate is retired');
select is(pg_temp.door(1, format('update public.services set name = ''Big mugs'' where id = %L', pg_temp.u(301))), 'written',
  'an item keeps the sale unit and the VAT rate it holds once the unit is archived and the rate retired');
select is((select default_sale_unit || '|' || vat_rate_id::text from public.services where id = pg_temp.u(301)), 'crate|' || pg_temp.u(501)::text,
  'and holds them still');

select * from finish();
rollback;
