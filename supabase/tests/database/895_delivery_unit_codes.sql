-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The customer's code on each unit (1401): a preferred code may ask that every unit delivered bears a code of its own. A
-- delivery then names as many codes as units, each once, and nothing moves without them. The codes stay on their delivery,
-- are never codes or tags of the business, and are read with the order. Before the first call of each function the session
-- forgets its plans, so that the call runs as on a new connection. Rolled back.
begin;
select plan(14);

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
select * from finish();
rollback;
