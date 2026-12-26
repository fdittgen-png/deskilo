-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A customer's own codes (1399): saved per customer, found on an order after our own codes and tags, and frozen on the
-- lines of an order when it is confirmed. Before the first call of each function the session forgets its plans, so that
-- the call runs as on a new connection. Rolled back.
begin;
select plan(75);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008982' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text, p_claims jsonb default '{}'::jsonb) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    (json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::jsonb || p_claims)::text, true);
  execute 'set local role authenticated';
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  execute 'reset role';
  return coalesce(v, 'null');
end $f$;
-- a refusal as its code, field and reason
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR % {%' then split_part(p_answer, ' ', 2) || ' ' || (d ->> 'field') || ' ' || (d ->> 'reason')
              when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
    from (select case when p_answer like 'ERR % {%' then substr(p_answer, strpos(p_answer, '{'))::jsonb end as d) x
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'customercodes' || n || '@example.test', '', now(), now(), now() from generate_series(1, 5) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there who writes orders and does
-- not see the stock; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Customer codes ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"invoicing": true, "standaloneInvoicing": true, "customerQuotes": true, "services": true, "stockManagement": true,
         "goodsDelivery": true, "stockTags": true, "billingCustomers": true, "salesOrders": true, "configurableSettings": true,
         "customerItemCodes": true}',
       '{"admin": ["issueInvoices"]}',
       'vat_registered', 'FR40303265045', '30326504500014', '4 avenue de Castelnau', 'Pézenas', '34120',
       '4 avenue de Castelnau, 34120 Pézenas' from generate_series(1, 2) n;
-- its first invoice waits for no answer about VAT
update public.workspaces set vat_regime_confirmed_at = now()
 where vat_regime_confirmed_at is null;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, active, valid_from)
values (pg_temp.u(301), pg_temp.u(101), 'Normal 20 %', 20, 'S', true, true, '2000-01-01');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Cups', 1000, true, 'piece', 'none', true),
  (pg_temp.u(403), pg_temp.u(101), 'Shirts', 1000, true, 'piece', 'none', true),
  (pg_temp.u(404), pg_temp.u(101), 'Old lamps', 1000, false, 'piece', 'none', true),
  (pg_temp.u(405), pg_temp.u(102), 'Their mugs', 1000, true, 'piece', 'none', true),
  (pg_temp.u(406), pg_temp.u(101), 'Bowls', 1000, true, 'piece', 'none', true);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'box', 'Box', 'count', 1, 1), (pg_temp.u(101), 'carton', 'Carton', 'count', 1, 1) on conflict do nothing;
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values
  (pg_temp.u(101), pg_temp.u(401), 'box', 12, 1), (pg_temp.u(101), pg_temp.u(401), 'carton', 48, 1);
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(403), 'size:m'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(403), 'size:xl');
insert into public.item_codes (workspace_id, item_id, unit, variant_id, code, kind) values
  (pg_temp.u(101), pg_temp.u(401), null, null, 'OWN-MUG', 'own'),
  (pg_temp.u(101), pg_temp.u(401), 'box', null, 'OWN-MUG-BOX', 'own'),
  (pg_temp.u(101), pg_temp.u(403), null, pg_temp.u(501), 'OWN-SHIRT-M', 'own'),
  (pg_temp.u(101), pg_temp.u(402), null, null, '4006381333931', 'gtin'),
  (pg_temp.u(101), pg_temp.u(406), null, null, '80614141123458', 'gtin'),
  (pg_temp.u(101), pg_temp.u(404), null, null, 'OWN-LAMP', 'own');
insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, item_id) values
  (pg_temp.u(101), 'E280689400008982', 'uid', 'item', pg_temp.u(402));
insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, item_id, state, retired_at) values
  (pg_temp.u(101), 'E280689400008983', 'uid', 'item', pg_temp.u(402), 'retired', now());
insert into public.stock_tags (workspace_id, code, tag_kind, owner_kind, location_id)
select pg_temp.u(101), 'E280689400008984', 'uid', 'place', l.id
  from public.stock_locations l where l.workspace_id = pg_temp.u(101) and l.code = 'MAIN';
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.customer(n int, w int, p_company text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(w),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
do $f$ begin
  perform set_config('c.a', pg_temp.customer(1, 101, 'Alder SARL'), false);
  perform set_config('c.b', pg_temp.customer(1, 101, 'Birch SARL'), false);
  perform set_config('c.other', pg_temp.customer(4, 102, 'Cedar SARL'), false);
end $f$;

-- saves a code of the customer named by the setting [p_customer] as user n and request r; the server's answer
create function pg_temp.save_code(r int, p_customer text, p_code jsonb, n int default 1, p_id text default null, p_revision int default null)
returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_customer_item_code_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), p_id, p_revision, pg_temp.u(r),
    case when p_customer is null then p_code else jsonb_build_object('customer_id', current_setting(p_customer)) || p_code end))
$$;
-- the contents of a code of item [p_item]
create function pg_temp.its(p_item int, p_code text, p_kind text default 'barcode', p_more jsonb default '{}'::jsonb) returns jsonb
language sql immutable as $$
  select jsonb_build_object('item_id', pg_temp.u(p_item), 'code', p_code, 'kind', p_kind) || p_more
$$;
-- what [p_code] means on an order for the customer, as user n
create function pg_temp.resolve(p_customer text, p_code text, n int default 1, w int default 101) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_item_code_resolve_v1(%L, %L, %L)::text',
    pg_temp.u(w), current_setting(p_customer), p_code))
$$;
-- that answer in short: how it matched, the item, the variant and the unit
create function pg_temp.means(p_customer text, p_code text, n int default 1) returns text language sql as $$
  select case when a like 'ERR %' then pg_temp.told(a)
              else concat_ws(' ', a::jsonb ->> 'kind', a::jsonb ->> 'matched_by', a::jsonb #>> '{item,name}',
                             a::jsonb #>> '{variant,label}', a::jsonb #>> '{unit,unit}') end
    from pg_temp.resolve(p_customer, p_code, n) a
$$;
create function pg_temp.switch(p_key text, p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_key, p_on) where id = pg_temp.u(101)
$$;

-- ── saving ──
discard plans;
do $f$ begin perform set_config('k.a', pg_temp.save_code(1, 'c.a', pg_temp.its(401, 'ART-7', 'barcode', '{"preferred": true}')), false); end $f$;
select is(current_setting('k.a')::jsonb - 'code_id', '{"revision": 1, "replayed": false}'::jsonb, 'a code of the first customer is saved');
select is(pg_temp.told(pg_temp.save_code(2, 'c.b', pg_temp.its(402, 'ART-7'))), 'ok', 'another customer calls another item so');
select is(pg_temp.means('c.a', 'ART-7'), 'item customer_code Mugs', 'the code of the first customer finds its item');
select is(pg_temp.means('c.b', 'ART-7'), 'item customer_code Cups', 'the same code of the second finds the other');
select is(pg_temp.told(pg_temp.save_code(3, 'c.a', pg_temp.its(402, 'ART-7'))), 'DKG11 code code_duplicate', 'the same code twice for one customer is refused');
select is(pg_temp.save_code(1, 'c.a', pg_temp.its(401, 'ART-7', 'barcode', '{"preferred": true}'))::jsonb,
  current_setting('k.a')::jsonb || '{"replayed": true}', 'the same request again answers the first code');
select is((select count(*)::int from public.customer_item_codes where customer_id = current_setting('c.a')::uuid), 1, 'and saved it once');
select is(pg_temp.told(pg_temp.save_code(1, 'c.a', pg_temp.its(401, 'ART-8'))), 'DKG07', 'the same request with other contents is refused');

-- ── the fields ──
select is(pg_temp.told(pg_temp.save_code(x.r, 'c.a', x.body)), x.answer, x.says) from (values
  (11, pg_temp.its(405, 'X-1'), 'DKG11 item_id item_foreign', 'an item of another business is refused'),
  (12, pg_temp.its(401, 'X-1', 'barcode', jsonb_build_object('variant_id', pg_temp.u(501))), 'DKG11 variant_id variant_unknown', 'a variant of another item is refused'),
  (13, pg_temp.its(402, 'X-1', 'barcode', '{"unit": "box"}'), 'DKG11 unit unit_not_of_item', 'a unit the item has not is refused'),
  (14, pg_temp.its(401, 'X-1', 'barcode', jsonb_build_object('customer_id', current_setting('c.other'))), 'DKG11 customer_id unknown_reference', 'a customer of another business is refused'),
  (15, pg_temp.its(401, 'X-1', 'barcode', jsonb_build_object('customer_id', pg_temp.u(202))), 'DKG11 customer_id unknown_reference', 'a coworker is no customer'),
  (16, pg_temp.its(401, '  '), 'DKG11 code code_malformed', 'an empty code is refused'),
  (17, pg_temp.its(401, repeat('9', 97)), 'DKG11 code code_malformed', 'a code of 97 characters is refused'),
  (18, pg_temp.its(401, 'NOT-HEX', 'rfid'), 'DKG11 code code_malformed', 'an RFID code that is no tag code is refused'),
  (19, pg_temp.its(401, 'X-1', 'qr'), 'DKG11 kind unknown', 'another kind is refused'),
  (20, pg_temp.its(401, 'X-1', 'barcode', '{"preferred": "perhaps"}'), 'DKG11 preferred malformed', 'a preference that is no yes or no is refused'),
  (21, pg_temp.its(401, 'X-1', 'barcode', '{"customer_id": "somebody"}'), 'DKG11 customer_id malformed', 'a customer that is no id is refused'),
  (22, pg_temp.its(402, repeat('9', 96)), 'ok', 'a code of 96 characters is saved')) x(r, body, answer, says);
select is(pg_temp.told(pg_temp.save_code(23, 'c.a', pg_temp.its(401, 'ART-7-NEW', 'barcode', '{"preferred": true}'))),
  'DKG11 preferred preferred_twice', 'a second preferred code of the same item is refused');
select is(pg_temp.told(pg_temp.save_code(24, 'c.a', pg_temp.its(401, 'ART-7-BOX', 'reference', '{"preferred": true, "unit": "box"}'))),
  'ok', 'the box has a preferred code of its own');
select is(pg_temp.told(pg_temp.save_code(25, 'c.a', pg_temp.its(403, 'SHIRT-9', 'reference',
  jsonb_build_object('preferred', true, 'variant_id', pg_temp.u(502))))), 'ok', 'a variant too');
select is(pg_temp.told(pg_temp.save_code(26, 'c.a', pg_temp.its(406, 'e2 80 68:94-00 00 89 85', 'rfid'))), 'ok', 'an RFID code is saved');
select is((select code from public.customer_item_codes where kind = 'rfid' and customer_id = current_setting('c.a')::uuid),
  'E280689400008985', 'without its spaces and in capitals, as our tags are');

-- ── what a code means on an order ──
do $f$ declare v text; begin
  -- codes of the customer that are also ours
  v := pg_temp.save_code(31, 'c.a', pg_temp.its(402, 'OWN-MUG'));
  v := pg_temp.save_code(32, 'c.a', pg_temp.its(401, 'E280689400008982', 'rfid'));
  v := pg_temp.save_code(33, 'c.a', pg_temp.its(401, 'E280689400008983', 'rfid'));
  v := pg_temp.save_code(34, 'c.a', pg_temp.its(406, 'E280689400008984', 'rfid'));
  -- the same characters under two kinds: two articles, and one article
  v := pg_temp.save_code(35, 'c.a', pg_temp.its(401, 'TWO', 'barcode'));
  v := pg_temp.save_code(36, 'c.a', pg_temp.its(402, 'TWO', 'reference'));
  v := pg_temp.save_code(37, 'c.a', pg_temp.its(406, 'SAME', 'barcode'));
  v := pg_temp.save_code(38, 'c.a', pg_temp.its(406, 'SAME', 'reference'));
  v := pg_temp.save_code(39, 'c.a', pg_temp.its(404, 'LAMP-1'));
  v := pg_temp.save_code(40, 'c.a', pg_temp.its(406, 'GONE', 'barcode', '{"active": false}'));
end $f$;
discard plans;
select is(pg_temp.resolve('c.a', 'OWN-MUG', 3)::jsonb,
  jsonb_build_object('kind', 'item', 'matched_by', 'own_code', 'code', 'OWN-MUG',
                     'item', jsonb_build_object('id', pg_temp.u(401), 'name', 'Mugs', 'unit', 'piece')),
  'a code that is also ours is ours and says so, for whoever writes orders without seeing the stock');
select is(pg_temp.means('c.a', x.code), x.answer, x.says) from (values
  ('OWN-MUG-BOX', 'item unit_code Mugs box', 'our code of a unit names the unit'),
  ('OWN-SHIRT-M', 'variant own_code Shirts size:m', 'our code of a variant names the variant'),
  ('4006381333931', 'item gtin Cups', 'our barcode'),
  ('04006381333931', 'item gtin Cups', 'and the same number in its longer form'),
  ('e2 80 68 94 00 00 89 82', 'item tag Cups', 'a tag in force comes before the customer''s code'),
  ('3074257BF7194E4000001A85', 'item sgtin Bowls', 'a tag that carries the number of our barcode'),
  ('E280689400008983', 'item customer_code Mugs', 'a retired tag does not'),
  ('E280689400008984', 'item customer_code Bowls', 'the tag of a place is no article'),
  ('e280689400008985', 'item customer_code Bowls', 'an RFID code of the customer is read as our tags are'),
  ('ART-7-BOX', 'item customer_code Mugs box', 'a customer''s code of a unit names the unit'),
  ('SHIRT-9', 'variant customer_code Shirts size:xl', 'a customer''s code of a variant names the variant'),
  ('art-7', 'unknown', 'a barcode is compared exactly'),
  ('SAME', 'item customer_code Bowls', 'two kinds of code for one article are one answer'),
  ('OWN-LAMP', 'unknown', 'our code of an item no longer used is unknown'),
  ('LAMP-1', 'unknown', 'the customer''s code of such an item too'),
  ('GONE', 'unknown', 'a code no longer used is unknown'),
  ('', 'unknown', 'nothing is unknown')) x(code, answer, says);
select is((select pg_temp.told(a) || ' ' || (select string_agg(e ->> 'name', ', ') from jsonb_array_elements(substr(a, strpos(a, '{'))::jsonb -> 'articles') e)
             from pg_temp.resolve('c.a', 'TWO') a),
  'DKG11 code code_duplicate Cups, Mugs', 'a code of two articles is refused with both named');

do $f$ begin perform pg_temp.switch('stockTags', false); end $f$;
select is(pg_temp.means('c.a', 'E280689400008982'), 'item customer_code Mugs', 'without tags of our own the customer''s RFID code is found');
do $f$ begin perform pg_temp.switch('stockTags', true); end $f$;

-- ── who may ──
select is(pg_temp.told(pg_temp.save_code(51, 'c.a', pg_temp.its(401, 'X-2'), 2)), 'DKN01', 'a coworker without rights saves none');
select is(pg_temp.told(pg_temp.save_code(52, 'c.a', pg_temp.its(401, 'X-2'), 4)), 'DKN01', 'nor does the owner of another business');
select is(pg_temp.means('c.a', 'ART-7', 2) || ' ' || pg_temp.means('c.a', 'ART-7', 4), 'DKN01 DKN01', 'neither of them learns what a code means');
select is(pg_temp.told(pg_temp.resolve('c.a', 'ART-7', 4, 102)), 'DKG11 customer_id unknown_reference', 'a business asks for its own customers only');
create function pg_temp.list(n int, p_customer text, p_item text, w int default 101) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.customer_item_codes_v1(%L, %L, %L)::text', pg_temp.u(w), p_customer, p_item))
$$;
discard plans;
select is((select jsonb_agg(e - 'id') from jsonb_array_elements(pg_temp.list(3, current_setting('c.b'), null)::jsonb) e),
  jsonb_build_array(jsonb_build_object('customer', jsonb_build_object('id', current_setting('c.b'), 'name', 'Birch SARL'),
    'item', jsonb_build_object('id', pg_temp.u(402), 'name', 'Cups', 'unit', 'piece', 'active', true), 'variant', null, 'unit', null,
    'code', 'ART-7', 'kind', 'barcode', 'preferred', false, 'per_unit', false, 'active', true, 'revision', 1)),
  'the codes of one customer, with the names a card shows');
select is((select string_agg(e #>> '{customer,name}' || ' ' || (e ->> 'code'), ', ')
             from jsonb_array_elements(pg_temp.list(1, null, pg_temp.u(402)::text)::jsonb) e where length(e ->> 'code') < 96),
  'Alder SARL OWN-MUG, Alder SARL TWO, Birch SARL ART-7', 'the codes of one item, by customer');
select is(pg_temp.told(pg_temp.list(1, null, null)) || ' ' || pg_temp.told(pg_temp.list(1, current_setting('c.a'), pg_temp.u(401)::text)),
  'DKG11 request malformed DKG11 request malformed', 'a list is asked for one customer or one item');
select is(pg_temp.told(pg_temp.list(2, current_setting('c.a'), null)) || ' ' || pg_temp.told(pg_temp.list(4, current_setting('c.a'), null)),
  'DKN01 DKN01', 'a coworker without rights and another business read no list');
select is(pg_temp.list(4, current_setting('c.a'), null, 102), '[]', 'another business finds none under its own name');
select is((select string_agg(pg_temp.run_as(n, 'select count(*)::text from public.customer_item_codes'), ' ' order by n) from generate_series(1, 4) n),
  '16 0 16 0', 'the table itself shows the codes to whoever may read the customers, and to nobody else');
-- the administrator with the rights over the stock alone, and then with a right over the customers alone
create function pg_temp.admin_may(p_rights jsonb) returns void language sql as $$
  update public.workspaces set role_permissions = jsonb_build_object('admin', p_rights) where id = pg_temp.u(101)
$$;
create function pg_temp.admin_reads() returns text language sql as $$
  select concat_ws(' ', pg_temp.run_as(3, 'select count(*)::text from public.customer_item_codes'),
    pg_temp.told(pg_temp.list(3, current_setting('c.a'), null)), pg_temp.told(pg_temp.list(3, null, pg_temp.u(402)::text)))
$$;
do $f$ begin perform pg_temp.admin_may('["viewStock", "manageStock"]'); end $f$;
select is(pg_temp.admin_reads() || ' ' || pg_temp.told(pg_temp.save_code(53, 'c.a', pg_temp.its(401, 'X-2'), 3)), '0 DKN01 DKN01 DKN01',
  'who may only see and manage the stock reads no row and no list, and saves none');
do $f$ begin perform pg_temp.admin_may('["manageBillingCustomers"]'); end $f$;
select is(pg_temp.admin_reads() || ' ' || pg_temp.told(pg_temp.save_code(54, 'c.a', pg_temp.its(401, 'X-2'), 3)), '16 ok ok DKN01',
  'who may only read the customers reads them by customer and by item, and saves none');
do $f$ begin perform pg_temp.admin_may('["manageBillingCustomers", "manageStock"]'); end $f$;
select is(pg_temp.told(pg_temp.save_code(55, 'c.a', pg_temp.its(401, 'X-2'), 3)), 'ok', 'saving takes both rights');
do $f$ begin perform pg_temp.admin_may('["issueInvoices"]'); end $f$;
select is(pg_temp.told(pg_temp.run_as(1, format('update public.customer_item_codes set code = ''Y'' where customer_id = %L', current_setting('c.a')))),
  '42501', 'nobody writes the table');

-- ── on an order ──
create function pg_temp.goods(p_name text, p_item int, p_unit text default 'piece', p_more jsonb default '{}'::jsonb) returns jsonb language sql as $$
  select jsonb_build_object('description', p_name, 'quantity', '1', 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(p_item), 'base_quantity', '1',
    'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62')) || p_more
$$;
create function pg_temp.save(p_order text, p_customer text, p_lines jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, %L, %L, %L, null, null, '', '', %L::jsonb, null)::text$s$,
    pg_temp.u(101), p_order,
    (select r.draft_version from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'),
    current_setting(p_customer), p_lines))
$$;
create function pg_temp.confirm(p_order text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), p_order,
      r.revision, r.draft_version))
    from public.customer_order_revisions r where r.order_id = p_order::uuid and r.status = 'draft'
$$;
-- the lines of [p_order]'s newest revision with the customer's code, and whether that is the frozen one; null without the key
create function pg_temp.printed(p_order text) returns text language sql as $$
  select (select string_agg((l ->> 'description') || '=' || coalesce(v -> 'line_customer_code' -> (l ->> 'line_id') ->> 'code', '-'), ' ' order by l ->> 'description')
            from jsonb_array_elements(x.lines) l) || ' ' || (v ->> 'line_customer_code_frozen')
    from (select r.lines, public.customer_order_json(o) -> 'revisions' -> -1 as v
            from public.customer_orders o join public.customer_order_revisions r on r.order_id = o.id
           where o.id = p_order::uuid order by r.revision desc limit 1) x
$$;
do $f$ begin
  perform set_config('o.a', pg_temp.save(null, 'c.a', jsonb_build_array(pg_temp.goods('1 mug', 401), pg_temp.goods('2 box', 401, 'box'),
    pg_temp.goods('3 carton', 401, 'carton'), pg_temp.goods('4 cup', 402),
    pg_temp.goods('5 shirt m', 403, 'piece', jsonb_build_object('variant_id', pg_temp.u(501))),
    pg_temp.goods('6 shirt xl', 403, 'piece', jsonb_build_object('variant_id', pg_temp.u(502)))))::jsonb ->> 'order_id', false);
end $f$;
discard plans;
select is(pg_temp.printed(current_setting('o.a')), '1 mug=ART-7 2 box=ART-7-BOX 3 carton=ART-7 4 cup=- 5 shirt m=- 6 shirt xl=SHIRT-9 false',
  'a draft names the preferred code of each line: of its unit, else the one without a unit');
discard plans;
select is(pg_temp.told(pg_temp.confirm(current_setting('o.a'))), 'ok', 'the order is confirmed');
select is(pg_temp.told(pg_temp.save_code(61, null, '{"code": "ART-8"}', 1, current_setting('k.a')::jsonb ->> 'code_id', 2)),
  'DKG10', 'a revision that is not the newest is refused');
select is(pg_temp.save_code(62, null, '{"code": "ART-8"}', 1, current_setting('k.a')::jsonb ->> 'code_id', 1)::jsonb - 'code_id',
  '{"revision": 2, "replayed": false}'::jsonb, 'the code is changed, everything else stays');
select is(pg_temp.means('c.a', 'ART-8') || ', ' || pg_temp.means('c.a', 'ART-7'), 'item customer_code Mugs, unknown', 'the new code is found, the old one is not');
select is(pg_temp.printed(current_setting('o.a')), '1 mug=ART-7 2 box=ART-7-BOX 3 carton=ART-7 4 cup=- 5 shirt m=- 6 shirt xl=SHIRT-9 true',
  'the confirmed order keeps the code it froze');
select is(pg_temp.told(pg_temp.run_as(1, format('select public.save_customer_item_code_v1(%L, gen_random_uuid(), 1, gen_random_uuid(), ''{}'')::text', pg_temp.u(101)))),
  'DKG04', 'a code that is none of the business is refused');

-- ── a unit a code names stays with its item ──
-- our own code of the box goes first: it would keep the unit by itself
delete from public.item_codes where workspace_id = pg_temp.u(101) and code = 'OWN-MUG-BOX';
create function pg_temp.units(p_units jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.save_stock_item_v1(%L, %L, %s, gen_random_uuid(), %L::jsonb)::text', pg_temp.u(101), pg_temp.u(401),
    (select stock_revision from public.services where id = pg_temp.u(401)), jsonb_build_object('units', p_units)))
$$;
select is(pg_temp.told(pg_temp.units('[{"unit": "carton", "factor_num": 48, "factor_den": 1}]')), 'DKG11 units unit_in_use',
  'the box cannot be taken from the item while a customer''s code names it');
select is(pg_temp.told(pg_temp.units('[{"unit": "box", "factor_num": 12, "factor_den": 1}]')), 'ok', 'the carton, which none names, can');

-- ── switched off ──
do $f$ begin
  perform pg_temp.switch('customerItemCodes', false);
  perform set_config('o.b', pg_temp.save(null, 'c.a', jsonb_build_array(pg_temp.goods('1 mug', 401)))::jsonb ->> 'order_id', false);
end $f$;
select is(pg_temp.told(pg_temp.save_code(71, 'c.a', pg_temp.its(401, 'X-3'))) || ' ' || pg_temp.means('c.a', 'ART-8') || ' '
  || pg_temp.told(pg_temp.list(1, current_setting('c.a'), null)), 'DKG01 DKG01 DKG01', 'switched off, every command is refused');
select is(pg_temp.printed(current_setting('o.b')) is null and pg_temp.printed(current_setting('o.a')) is null, true, 'no order has the key');
select is(pg_temp.told(pg_temp.confirm(current_setting('o.b'))), 'ok', 'an order is confirmed without it');
do $f$ begin perform pg_temp.switch('customerItemCodes', true); perform pg_temp.switch('stockManagement', false); end $f$;
select is(pg_temp.means('c.a', 'ART-8'), 'DKG01', 'without the stock the codes are off too');
do $f$ begin perform pg_temp.switch('stockManagement', true); end $f$;
select is(pg_temp.printed(current_setting('o.b')), null, 'switched on again, that order gets no code afterwards');
select is(pg_temp.printed(current_setting('o.a')), '1 mug=ART-7 2 box=ART-7-BOX 3 carton=ART-7 4 cup=- 5 shirt m=- 6 shirt xl=SHIRT-9 true',
  'the one that froze its codes shows them again');
select is((select count(*)::int from public.item_codes where workspace_id = pg_temp.u(101)) || ' '
  || (select count(*)::int from public.stock_tags where workspace_id = pg_temp.u(101)), '5 3', 'none of them became a code or a tag of ours');

select * from finish();
rollback;
