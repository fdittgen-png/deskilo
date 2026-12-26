-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The customer's code on each unit (1401): a preferred code may ask that every unit delivered bears a code of its own. A
-- delivery then names as many codes as units, each once, and nothing moves without them. The codes stay on their delivery,
-- are never codes or tags of the business, and are read with the order. Before the first call of each function the session
-- forgets its plans, so that the call runs as on a new connection. Rolled back.
begin;
select plan(79);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00008953' || lpad(n::text, 4, '0'))::uuid;
$$;
-- the answer of [p_sql] as user n, or ERR, the code and its detail
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims',
    json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
-- a refusal as its code and its facts without the line; ok for any other answer
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR % {%'
              then split_part(p_answer, ' ', 2) || ' ' || ((substr(p_answer, strpos(p_answer, '{'))::jsonb - 'line_id')::text)
              when p_answer like 'ERR %' then p_answer else 'ok' end
$$;
create function pg_temp.place(p_kind text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = p_kind order by created_datetime limit 1
$f$;
create function pg_temp.switch(p_key text, p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_key, p_on) where id = pg_temp.u(101)
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'unitcodes' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there who writes orders and does
-- not see the stock; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions,
                               vat_regime, vat_id, legal_id, street, city, postal_code, address)
select pg_temp.u(100 + n), 'Unit codes ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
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
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, tag_mode) values
  (pg_temp.u(401), pg_temp.u(101), 'Mugs', 1000, true, 'piece', 'none', true, null),
  (pg_temp.u(402), pg_temp.u(101), 'Baskets', 1000, true, 'piece', 'serial', true, 'per_unit'),
  (pg_temp.u(403), pg_temp.u(101), 'Cups', 1000, true, 'piece', 'none', true, null);
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'box', 'Box', 'count', 1, 1) on conflict do nothing;
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values
  (pg_temp.u(101), pg_temp.u(401), 'box', 12, 1);
delete from public.validation_policies where workspace_id in (pg_temp.u(101), pg_temp.u(102));

create function pg_temp.customer(p_company text) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.billing_customer_create_v1(%L, %L::jsonb, ''business'')::text', pg_temp.u(101),
    jsonb_build_object('company', p_company, 'street', '1 rue du Port', 'postal_code', '34120', 'city', 'Pezenas',
                       'country_code', 'FR', 'vat_id', 'FR12345678901')))
$$;
do $f$ begin
  perform set_config('c.a', pg_temp.customer('Alder SARL'), false);
  perform set_config('c.b', pg_temp.customer('Birch SARL'), false);
end $f$;

-- saves a code of the customer named by the setting [p_customer] as request r: a new one, or the one [p_id] at its revision
create function pg_temp.save_code(r int, p_customer text, p_code jsonb, p_id text default null) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.save_customer_item_code_v1(%L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), p_id, (select c.revision from public.customer_item_codes c where c.id = p_id::uuid), pg_temp.u(r),
    case when p_id is null then jsonb_build_object('customer_id', current_setting(p_customer)) || p_code else p_code end))
$$;
-- the contents of a code of item [p_item]
create function pg_temp.its(p_item int, p_code text, p_more jsonb default '{}'::jsonb) returns jsonb language sql immutable as $$
  select jsonb_build_object('item_id', pg_temp.u(p_item), 'code', p_code, 'kind', 'barcode') || p_more
$$;
create function pg_temp.id_of(p_code text) returns text language sql stable as $$
  select id::text from public.customer_item_codes where workspace_id = pg_temp.u(101) and code = p_code
$$;

-- ── a code may ask for one on each unit ──
-- whether the code asks for one per unit, as the list of the customer's codes says it
create function pg_temp.asks(p_code text) returns text language sql as $$
  select e ->> 'per_unit' from jsonb_array_elements(pg_temp.run_as(1, format('select public.customer_item_codes_v1(%L, %L)::text',
      pg_temp.u(101), (select customer_id from public.customer_item_codes where id = pg_temp.id_of(p_code)::uuid)))::jsonb) e
   where e ->> 'code' = p_code
$$;
discard plans;
select is(pg_temp.told(pg_temp.save_code(1, 'c.a', pg_temp.its(401, 'A-MUG', '{"preferred": true}'))), 'ok', 'a code is saved');
discard plans;
select is(pg_temp.asks('A-MUG'), 'false', 'without a word it asks for nothing on the units');
select is(pg_temp.told(pg_temp.save_code(2, 'c.a', '{"per_unit": true}', pg_temp.id_of('A-MUG'))), 'ok', 'it is told to ask for a code on each');
select is(pg_temp.asks('A-MUG'), 'true', 'and the list says so');
select is(pg_temp.told(pg_temp.save_code(3, 'c.a', '{"unit": ""}', pg_temp.id_of('A-MUG'))) || ' ' || pg_temp.asks('A-MUG'), 'ok true',
  'a save that says nothing about it keeps it');
select is(pg_temp.told(pg_temp.save_code(4, 'c.a', pg_temp.its(403, 'A-CUP', '{"per_unit": true}'))),
  'DKG11 {"field": "per_unit", "reason": "needs_preferred"}', 'only a preferred code may ask for it');
select is(pg_temp.told(pg_temp.save_code(5, 'c.a', '{"preferred": false}', pg_temp.id_of('A-MUG'))),
  'DKG11 {"field": "per_unit", "reason": "needs_preferred"}', 'and stays preferred while it does');
select is(pg_temp.told(pg_temp.save_code(6, 'c.a', '{"per_unit": "maybe"}', pg_temp.id_of('A-MUG'))),
  'DKG11 {"field": "per_unit", "reason": "malformed"}', 'it is yes or no');
select is(pg_temp.told(pg_temp.save_code(7, 'c.a', '{"preferred": false, "per_unit": false}', pg_temp.id_of('A-MUG'))) || ' ' || pg_temp.asks('A-MUG'),
  'ok false', 'both are taken back together');
do $f$ begin
  perform pg_temp.save_code(8, 'c.a', '{"preferred": true, "per_unit": true}', pg_temp.id_of('A-MUG'));
  perform pg_temp.save_code(9, 'c.a', pg_temp.its(402, 'A-BASKET', '{"preferred": true, "per_unit": true}'));
  -- the other customer numbers the boxes, and calls a single mug something without asking for more
  perform pg_temp.save_code(10, 'c.b', pg_temp.its(401, 'B-BOX', '{"preferred": true, "per_unit": true, "unit": "box"}'));
  perform pg_temp.save_code(11, 'c.b', pg_temp.its(401, 'B-MUG', '{"preferred": true}'));
end $f$;
select is((select string_agg(code || ':' || per_unit, ' ' order by code collate "C") from public.customer_item_codes where workspace_id = pg_temp.u(101)),
  'A-BASKET:true A-MUG:true B-BOX:true B-MUG:false', 'fixture: what the two customers ask for');

-- ── where the codes of the units stand ──
select is((select string_agg(c.column_name::text, ' ' order by c.ordinal_position) from information_schema.columns c
            where c.table_schema = 'public' and c.table_name = 'goods_delivery_line_codes'
              and not (c.column_name = any (public.system_column_names()))),
  'workspace_id delivery_id delivery_line_id position code', 'a code stands on its delivery and its line, at its place');
select is((select string_agg(p.policyname || ':' || p.cmd, ' ' order by p.policyname collate "C") from pg_policies p
            where p.schemaname = 'public' and p.tablename = 'goods_delivery_line_codes'),
  'goods_delivery_line_codes_select:SELECT mcp_delegated_deny:ALL', 'it is read by its own policy and written by none');
select is((select regexp_replace(a.qual, 'goods_delivery_line_codes', 't', 'g') from pg_policies a where a.policyname = 'goods_delivery_line_codes_select'),
  (select regexp_replace(b.qual, 'goods_delivery_lines', 't', 'g') from pg_policies b where b.policyname = 'goods_delivery_lines_select'),
  'the same one as the delivered lines have');
select is((select count(*)::int from public.export_tables where table_name = 'goods_delivery_line_codes' and required_permission is null), 1,
  'the data export of the business holds it');

-- ── a delivery names them ──
create function pg_temp.receive(r int, p_item int, p_qty text, p_lot text default null, p_tags text[] default null) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(r),
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('item_id', pg_temp.u(p_item), 'quantity', p_qty, 'from', pg_temp.place('supplier'),
      'to', (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'),
      'new_lot', case when p_lot is not null then jsonb_build_object('code', p_lot, 'total_cost_minor', '100') end,
      'units', (select jsonb_agg(jsonb_build_object('tag', x)) from unnest(p_tags) x))))))
$$;
create function pg_temp.goods(p_name text, p_item int, p_quantity text, p_unit text default 'piece') returns jsonb language sql as $$
  select jsonb_build_object('description', p_name, 'quantity', p_quantity, 'unit_price', '10',
    'basis', 'net', 'supply', 'goods', 'item_id', pg_temp.u(p_item), 'base_quantity', '1',
    'unit', jsonb_build_object('code', p_unit, 'label', p_unit, 'un_ece_code', 'C62'))
$$;
create function pg_temp.draft_of(p_customer text, p_lines jsonb) returns text language sql as $$
  select pg_temp.run_as(1, format(
    $s$select public.save_customer_order_draft_v1(%L, null, null, %L, null, null, '', '', %L::jsonb, null)::text$s$,
    pg_temp.u(101), current_setting(p_customer), p_lines))::jsonb ->> 'order_id'
$$;
-- a confirmed order of [p_lines] for the customer named by the setting [p_customer]; its id
create function pg_temp.order_of(p_customer text, p_lines jsonb) returns text language plpgsql as $f$
declare v text := pg_temp.draft_of(p_customer, p_lines); a text;
begin
  select pg_temp.run_as(1, format('select public.confirm_customer_order_v1(%L, %L, %s, %s)::text', pg_temp.u(101), v, r.revision, r.draft_version))
    into a from public.customer_order_revisions r where r.order_id = v::uuid and r.status = 'draft';
  if a like 'ERR %' then raise exception 'the order was refused: %', a; end if;
  return v;
end $f$;
create function pg_temp.line(p_order text, p_name text) returns text language sql stable as $$
  select e ->> 'line_id' from public.customer_order_revisions r, jsonb_array_elements(r.lines) e
   where r.order_id = p_order::uuid and e ->> 'description' = p_name order by r.revision desc limit 1
$$;
-- one delivered line as a part
create function pg_temp.part(p_name text, p_quantity text, p_codes jsonb default null, p_picks jsonb default null) returns jsonb language sql immutable as $$
  select jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('name', p_name, 'quantity', p_quantity, 'unit_codes', p_codes, 'picks', p_picks)))
$$;
-- delivers [p_parts] from the order named by the setting [p_order] as request r and user n
create function pg_temp.deliver(p_order text, p_parts jsonb, r int, n int default 1) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting(p_order),
    (select jsonb_agg((p - 'name') || jsonb_build_object('line_id', pg_temp.line(current_setting(p_order), p ->> 'name'))) from jsonb_array_elements(p_parts) p),
    pg_temp.u(r)))
$$;
-- everything a delivery writes: deliveries, lines, codes and the sales of the stock
create function pg_temp.recorded() returns text language sql stable as $$
  select concat_ws('/', (select count(*) from public.goods_deliveries where workspace_id = pg_temp.u(101)),
    (select count(*) from public.goods_delivery_lines where workspace_id = pg_temp.u(101)),
    (select count(*) from public.goods_delivery_line_codes where workspace_id = pg_temp.u(101)),
    (select count(*) from public.stock_movements where workspace_id = pg_temp.u(101) and reason = 'sale'))
$$;
-- the codes request r recorded, by line, in their order
create function pg_temp.codes(r int) returns text language sql stable as $$
  select string_agg(x.codes, ' | ' order by x.codes collate "C")
    from (select string_agg(c.position || ':' || c.code, ' ' order by c.position) as codes
            from public.goods_deliveries d join public.goods_delivery_line_codes c on c.delivery_id = d.id
           where d.workspace_id = pg_temp.u(101) and d.request_id = pg_temp.u(r) group by c.delivery_line_id) x
$$;
do $f$
declare v text;
begin
  select string_agg(pg_temp.told(x), ',') into v from unnest(array[pg_temp.receive(101, 401, '100'), pg_temp.receive(102, 403, '10'),
    pg_temp.receive(103, 402, '3', 'B1', array['E280689500000001', 'E280689500000002', 'E280689500000003'])]) x;
  if v <> 'ok,ok,ok' then raise exception 'the goods were refused: %', v; end if;
  perform set_config('o.a', pg_temp.order_of('c.a', jsonb_build_array(pg_temp.goods('Mugs', 401, '20'), pg_temp.goods('More mugs', 401, '9'),
    pg_temp.goods('Baskets', 402, '3'), pg_temp.goods('Cups', 403, '6'), pg_temp.goods('Boxed mugs', 401, '1', 'box'))), false);
  perform set_config('o.b', pg_temp.order_of('c.b', jsonb_build_array(pg_temp.goods('Boxes', 401, '3', 'box'), pg_temp.goods('Mugs', 401, '5'))), false);
end $f$;
discard plans;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["U1", "U2"]'), 1001)),
  'DKJ10 {"pick": 1, "named": "2", "needed": "3", "reason": "unit_codes_count"}', 'three mugs with two codes are refused');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3'), 1002)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "3", "reason": "unit_codes_count"}', 'and without any');
select is(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["U1", "U2"]'), 1001)::text ~ pg_temp.line(current_setting('o.a'), 'Mugs'), true,
  'the refusal names the line');
select is(pg_temp.told(pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, ''order'', %L, %L::jsonb, %L)::text', pg_temp.u(101), current_setting('o.a'),
    jsonb_build_array(jsonb_build_object('line_id', replace(pg_temp.line(current_setting('o.a'), 'Mugs'), '-', ''), 'quantity', '3')), pg_temp.u(1007)))),
  'DKJ10 {"pick": 1, "named": "0", "needed": "3", "reason": "unit_codes_count"}', 'also when the line is spelt another way');
select is(pg_temp.recorded(), '0/0/0/0', 'nothing moved and nothing is recorded');
discard plans;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["U3", " U1 ", "U2"]'), 1003)), 'ok', 'with three they leave');
select is(pg_temp.codes(1003), '1:U3 2:U1 3:U2', 'the codes stand in the order they were read, without the blanks around them');
select is(pg_temp.recorded(), '1/1/3/1', 'one delivery, one line, three codes, one movement');
select is((select count(*)::int from public.stock_tags where workspace_id = pg_temp.u(101) and code in ('U1', 'U2', 'U3'))
        + (select count(*)::int from public.item_codes where workspace_id = pg_temp.u(101) and code in ('U1', 'U2', 'U3')), 0,
  'none of them became a tag or a code of the business');
select is(pg_temp.run_as(1, format('select public.customer_item_code_resolve_v1(%L, %L, ''U1'')::text', pg_temp.u(101), current_setting('c.a')))::jsonb ->> 'kind',
  'unknown', 'and nothing resolves one');

-- ── each code once in a delivery ──
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["V1", "V2", " V1"]'), 1004)),
  'DKJ10 {"code": "V1", "pick": 3, "reason": "unit_code_twice"}', 'one code twice on a line is refused');
select matches(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1', '["V1"]') || pg_temp.part('More mugs', '2', '["V2", "V1"]'), 1005),
  '^ERR DKJ10 .*"code": "V1".*"reason": "unit_code_twice"', 'and on two lines of one delivery');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1', '["U1"]') || pg_temp.part('More mugs', '1', '["V1"]'), 1006)),
  'ok', 'a code of an earlier delivery may come again');
select is(pg_temp.codes(1006), '1:U1 | 1:V1', 'each line keeps its own');

-- ── a code that cannot stand on a unit ──
do $f$ begin perform set_config('n.before', pg_temp.recorded(), false); end $f$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '2', x.codes), 1010)), x.answer, x.says)
  from (values
    (1, '["W1", "  "]'::jsonb, 'DKJ10 {"pick": 2, "reason": "unit_code_empty"}', 'an empty code is refused with its place'),
    (2, jsonb_build_array(repeat('x', 97), 'W2'), 'DKJ10 {"pick": 1, "reason": "unit_code_too_long"}', 'one of 97 characters too'),
    (3, '["W1", {"code": "W2"}]'::jsonb, 'DKJ10 {"pick": 2, "reason": "unit_codes_malformed"}', 'and one that is no text'),
    (4, '"W1"'::jsonb, 'DKJ10 {"pick": 1, "reason": "unit_codes_malformed"}', 'a single text is no list')
  ) x (n, codes, answer, says) order by x.n;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '0.5', '["W1"]'), 1011)),
  'DKJ10 {"pick": 1, "needed": "0.5", "reason": "unit_codes_not_whole"}', 'half a mug bears no code');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '2', '["W1", "W2"]'), 1012)),
  'DKJ10 {"pick": 1, "reason": "unit_codes_not_asked"}', 'codes on a line that asks for none are refused');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '2', '[]') || pg_temp.part('Mugs', '1'), 1013)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "1", "reason": "unit_codes_count"}', 'an empty list is no code, and the other line still asks');
select is(pg_temp.recorded(), current_setting('n.before'), 'none of these recorded anything');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1', jsonb_build_array(repeat('y', 96))) || pg_temp.part('Cups', '2', '[]'), 1014)),
  'ok', 'a code of 96 characters stands, and the cups leave without one');

-- ── a code that names a box ──
select is(pg_temp.told(pg_temp.deliver('o.b', pg_temp.part('Boxes', '2', '["B1"]'), 1020)),
  'DKJ10 {"pick": 1, "named": "1", "needed": "2", "reason": "unit_codes_count"}', 'two boxes ask for two codes');
select is(pg_temp.told(pg_temp.deliver('o.b', pg_temp.part('Boxes', '2', '["B1", "B2"]'), 1021)), 'ok', 'not for the pieces in them');
select is(pg_temp.told(pg_temp.deliver('o.b', pg_temp.part('Mugs', '1'), 1022)), 'ok', 'a single mug of the same customer asks for none');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Boxed mugs', '1', '["C1"]'), 1023)),
  'DKJ10 {"pick": 1, "named": "1", "needed": "12", "reason": "unit_codes_count"}', 'a code without a unit counts the pieces of a box');

-- ── beside the pieces of a serial item ──
create function pg_temp.tags(variadic p_numbers int[]) returns jsonb language sql immutable as $$
  select jsonb_agg(jsonb_build_object('tag', 'E28068950000000' || x)) from unnest(p_numbers) x
$$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Baskets', '2', null, pg_temp.tags(1, 2)), 1030)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "2", "reason": "unit_codes_count"}', 'two pieces named, their codes missing');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Baskets', '2', '["K1", "K2"]'), 1031)),
  'DKJ11 {"named": "0", "needed": "2"}', 'two codes, the pieces missing');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Baskets', '2', '["K1", "K2"]', pg_temp.tags(1, 2)), 1032)), 'ok', 'both are taken together');

-- ── what the customer asks for on the day of the delivery ──
do $f$ begin perform pg_temp.save_code(20, 'c.a', pg_temp.its(403, 'A-CUP', '{"preferred": true, "per_unit": true}')); end $f$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '1'), 1040)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "1", "reason": "unit_codes_count"}', 'asked for after the confirmation, the cups need one');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '1', '["Z1"]'), 1041)), 'ok', 'and leave with it');
do $f$ begin perform pg_temp.save_code(21, 'c.a', '{"per_unit": false}', pg_temp.id_of('A-CUP')); end $f$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '1'), 1042)), 'ok', 'no longer asked for, they leave without');
do $f$ begin perform pg_temp.save_code(22, 'c.a', '{"per_unit": true, "active": false}', pg_temp.id_of('A-CUP')); end $f$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Cups', '1', '["Z2"]'), 1043)),
  'DKJ10 {"pick": 1, "reason": "unit_codes_not_asked"}', 'a code no longer used asks for nothing');

-- ── the same request ──
do $f$ begin perform set_config('n.before', pg_temp.recorded(), false); end $f$;
select is(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["U3", " U1 ", "U2"]'), 1003)::jsonb ->> 'replayed', 'true', 'the same request again answers the same delivery');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '3', '["U3", "U1", "U4"]'), 1003)), 'ERR DKG30', 'with another code it is another request');
select is(pg_temp.recorded(), current_setting('n.before'), 'and is recorded once');

-- ── a quote and an invoice ask for them too ──
create function pg_temp.from_source(p_kind text, p_id text, p_line text, p_codes jsonb, r int) returns text language sql as $$
  select pg_temp.run_as(1, format('select public.deliver_goods_v1(%L, %L, %L, %L::jsonb, %L)::text', pg_temp.u(101), p_kind, p_id,
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object('line_id', p_line, 'quantity', '1', 'unit_codes', p_codes))), pg_temp.u(r)))
$$;
do $f$
declare v_q text; v_v text; v_today date := (now() at time zone 'Europe/Paris')::date;
begin
  v_q := pg_temp.run_as(1, format('select public.save_customer_quote_draft_v1(%L, null, null, %L, %L, null, '''', '''', '''', %L::jsonb, null)::text',
    pg_temp.u(101), current_setting('c.a'), v_today, jsonb_build_array(pg_temp.goods('Mugs', 401, '2'))))::jsonb ->> 'quote_id';
  perform pg_temp.run_as(1, format('select public.send_customer_quote_v1(%L, %L, 1, %s)::text', pg_temp.u(101), v_q,
    (select draft_version from public.customer_quote_revisions where quote_id = v_q::uuid and revision = 1)));
  perform pg_temp.run_as(1, format($s$select public.record_customer_quote_decision_v1(%L, %L, 1, 'accepted', %L, 'email', 'mail')::text$s$,
    pg_temp.u(101), v_q, v_today));
  perform set_config('q.a', v_q, false);
  perform set_config('q.l', (select r.lines #>> '{0,line_id}' from public.customer_quote_revisions r where r.quote_id = v_q::uuid), false);
  perform set_config('o.i', pg_temp.order_of('c.a', jsonb_build_array(pg_temp.goods('Mugs', 401, '4'))), false);
  perform pg_temp.run_as(1, format('select public.prepare_order_invoice_v1(%L, %L, %L, %L)::text', pg_temp.u(101), current_setting('o.i'),
    v_today, v_today + 30));
  v_v := pg_temp.run_as(1, format('select public.invoice_customer_order_v1(%L, %L, %s, %L)::text', pg_temp.u(101), current_setting('o.i'),
    (select revision from public.standalone_invoice_drafts where origin_order_id = current_setting('o.i')::uuid), pg_temp.u(1050)));
  if v_v like 'ERR%' then raise exception 'the invoice was refused: %', v_v; end if;
  perform set_config('i.a', v_v::jsonb ->> 'invoice_id', false);
end $f$;
select is(pg_temp.told(pg_temp.from_source('quote', current_setting('q.a'), current_setting('q.l'), null, 1051)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "1", "reason": "unit_codes_count"}', 'a quote asks for the code');
select is(pg_temp.told(pg_temp.from_source('quote', current_setting('q.a'), current_setting('q.l'), '["Q1"]', 1052)), 'ok', 'and takes it');
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Mugs'), null, 1053)),
  'DKJ10 {"pick": 1, "named": "0", "needed": "1", "reason": "unit_codes_count"}', 'an invoice too');
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Mugs'), '["I1"]', 1054)), 'ok', 'and takes it');
-- the same invoice made out to a member of the house, who is no customer and has no codes
alter table public.invoices disable trigger user;
update public.invoices set member_id = pg_temp.u(202) where id = current_setting('i.a')::uuid;
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Mugs'), '["I2"]', 1055)),
  'DKJ10 {"pick": 1, "reason": "unit_codes_not_asked"}', 'without a customer no code is asked for or taken');
select is(pg_temp.told(pg_temp.from_source('invoice', current_setting('i.a'), pg_temp.line(current_setting('o.i'), 'Mugs'), null, 1056)), 'ok', 'and the goods leave');
update public.invoices set member_id = current_setting('c.a')::uuid where id = current_setting('i.a')::uuid;
alter table public.invoices enable trigger user;

-- ── who delivers, who reads ──
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1', '["N1"]'), 1060, 3)), 'ok', 'who may deliver and does not see the stock enters the codes');
create function pg_temp.reads(n int) returns text language sql as $$
  select pg_temp.run_as(n, format('select (count(*) > 0)::text from public.goods_delivery_line_codes where workspace_id = %L', pg_temp.u(101)))
$$;
select is(pg_temp.reads(1) || ' ' || pg_temp.reads(3) || ' ' || pg_temp.reads(2) || ' ' || pg_temp.reads(4), 'true true false false',
  'whoever reads the deliveries reads the codes; a coworker without the right and another business read nothing');
select is(left(pg_temp.run_as(1, 'update public.goods_delivery_line_codes set code = ''X'''), 9), 'ERR 42501', 'nobody writes the table');

-- ── what is read back ──
create function pg_temp.json(p_order text) returns jsonb language sql stable as $$
  select public.customer_order_json(o) from public.customer_orders o where o.id = current_setting(p_order)::uuid
$$;
-- what a line of [p_answer] asks for: how many codes for one of its unit, and of which unit
create function pg_temp.wanted(p_answer jsonb, p_order text, p_name text) returns text language sql stable as $$
  select nullif(concat_ws(' ', x ->> 'codes_per_unit', x ->> 'unit'), '')
    from (select p_answer -> 'unit_codes' -> pg_temp.line(current_setting(p_order), p_name) as x) y
$$;
-- the codes of a line of [p_answer], a delivery beside the other in the order they were made
create function pg_temp.given(p_answer jsonb, p_line text) returns text language sql stable as $$
  select string_agg((select string_agg(c.value, ' ' order by c.o) from jsonb_array_elements_text(e.value -> 'codes') with ordinality c (value, o)), ' | ' order by e.o)
    from jsonb_array_elements(p_answer -> 'delivered_unit_codes' -> p_line) with ordinality e (value, o)
$$;
create function pg_temp.facts(n int, p_kind text, p_id text) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.goods_delivery_facts_v1(%L, %L, %L)::text', pg_temp.u(101), p_kind, p_id))
$$;
discard plans;
select is(concat_ws(', ', pg_temp.wanted(j, 'o.a', 'Mugs'), pg_temp.wanted(j, 'o.a', 'Baskets'), pg_temp.wanted(j, 'o.a', 'Boxed mugs')),
  '1 piece, 1 piece, 12 piece', 'the order says how many codes one unit of a line needs') from pg_temp.json('o.a') j;
select is(j -> 'unit_codes' ? pg_temp.line(current_setting('o.a'), 'Cups'), false, 'a line that asks for none has no entry') from pg_temp.json('o.a') j;
select is(concat_ws(', ', pg_temp.wanted(j, 'o.b', 'Boxes'), pg_temp.wanted(j, 'o.b', 'Mugs')), '1 box', 'a code of the box counts the boxes') from pg_temp.json('o.b') j;
select is(pg_temp.given(pg_temp.json('o.a'), pg_temp.line(current_setting('o.a'), 'More mugs')), 'V1', 'it says which codes left with a line');
select is((select string_agg((e ->> 'codes') || (e ->> 'delivered_on'), ' ') from jsonb_array_elements(
             pg_temp.json('o.b') -> 'delivered_unit_codes' -> pg_temp.line(current_setting('o.b'), 'Boxes')) e
            where e ->> 'delivery_id' = (select id::text from public.goods_deliveries where request_id = pg_temp.u(1021))),
  '["B1", "B2"]' || (now() at time zone 'Europe/Paris')::date, 'with the delivery and its day, in their order');
select is(pg_temp.given(pg_temp.json('o.i'), pg_temp.line(current_setting('o.i'), 'Mugs')), 'I1', 'an order tells what left with its invoice');
discard plans;
select is(pg_temp.facts(1, 'order', current_setting('o.a'))::jsonb -> 'unit_codes', pg_temp.json('o.a') -> 'unit_codes', 'the delivery sheet reads the same');
select is(pg_temp.facts(1, 'order', current_setting('o.a'))::jsonb -> 'delivered_unit_codes', pg_temp.json('o.a') -> 'delivered_unit_codes', 'and the same codes');
select is(f #>> array['unit_codes', current_setting('q.l'), 'codes_per_unit'] || ' ' || pg_temp.given(f, current_setting('q.l')), '1 Q1', 'also of a quote')
  from (select pg_temp.facts(1, 'quote', current_setting('q.a'))::jsonb f) x;
select is(f #>> array['unit_codes', pg_temp.line(current_setting('o.i'), 'Mugs'), 'codes_per_unit'] || ' ' || pg_temp.given(f, pg_temp.line(current_setting('o.i'), 'Mugs')),
  '1 I1', 'and of an invoice') from (select pg_temp.facts(1, 'invoice', current_setting('i.a'))::jsonb f) x;
select is(pg_temp.facts(4, 'order', current_setting('o.a')), 'ERR DKN01', 'another business reads no facts');
do $f$ begin
  perform set_config('o.d', pg_temp.draft_of('c.a', jsonb_build_array(pg_temp.goods('Mugs', 401, '1'))), false);
  perform set_config('o.c', pg_temp.order_of('c.a', jsonb_build_array(pg_temp.goods('Cups', 403, '1'))), false);
  update public.customer_item_codes set per_unit = false where id = pg_temp.id_of('A-BASKET')::uuid;
end $f$;
select is((pg_temp.json('o.d') ? 'unit_codes') or (pg_temp.json('o.c') ? 'unit_codes') or (pg_temp.json('o.c') ? 'delivered_unit_codes'), false,
  'a draft, and an order whose lines ask for nothing, say nothing');
select is(pg_temp.wanted(pg_temp.json('o.a'), 'o.a', 'Baskets'), null, 'read today: no longer asked for, no longer said');
-- a unit the item no longer converts: the order is still read
update public.customer_item_codes set unit = null, active = false where id = pg_temp.id_of('B-BOX')::uuid;
delete from public.item_units where item_id = pg_temp.u(401) and unit = 'box';
delete from public.unit_conversions where workspace_id = pg_temp.u(101) and 'box' in (from_unit, to_unit);
select is(concat_ws(', ', pg_temp.wanted(pg_temp.json('o.a'), 'o.a', 'Boxed mugs'), pg_temp.wanted(pg_temp.json('o.a'), 'o.a', 'Mugs')), '1 piece',
  'a unit that is no longer known stops no reading');

-- ── switched off ──
do $f$ begin perform pg_temp.switch('customerItemCodes', false); end $f$;
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1', '["S1"]'), 1070)),
  'DKJ10 {"pick": 1, "reason": "unit_codes_not_asked"}', 'switched off, codes are refused');
select is(pg_temp.told(pg_temp.deliver('o.a', pg_temp.part('Mugs', '1'), 1071)), 'ok', 'and none is asked for');
select is((pg_temp.json('o.a') ? 'unit_codes') or (pg_temp.facts(1, 'order', current_setting('o.a'))::jsonb ? 'unit_codes'), false, 'there is no such key');
select is(pg_temp.given(pg_temp.json('o.a'), pg_temp.line(current_setting('o.a'), 'More mugs')), 'V1', 'what was recorded stays readable');

-- ── a delivery that goes takes its codes with it ──
do $f$ declare v uuid := (select id from public.goods_deliveries where request_id = pg_temp.u(1006)); begin
  delete from public.goods_delivery_movements where delivery_line_id in (select id from public.goods_delivery_lines where delivery_id = v);
  delete from public.goods_delivery_lines where delivery_id = v;
  delete from public.goods_deliveries where id = v;
end $f$;
select is(pg_temp.codes(1006), null, 'none of its codes is left');
select * from finish();
rollback;
