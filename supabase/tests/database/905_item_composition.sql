-- SPDX-License-Identifier: AGPL-3.0-or-later
-- What an item is made of: a revision is written, never changed; what cannot be a composition is refused by name; and
-- item_parts_of takes a quantity apart into goods with stock. Rolled back.
begin;
select plan(60);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00009052' || lpad(n::text, 4, '0'))::uuid;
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
-- a refusal as its code, field and reason
create function pg_temp.told(p_answer text) returns text language sql immutable as $$
  select case when p_answer like 'ERR % {%' then concat_ws(' ', split_part(p_answer, ' ', 2), d ->> 'field', d ->> 'reason', d ->> 'feature')
              when p_answer like 'ERR %' then split_part(p_answer, ' ', 2) else 'ok' end
    from (select case when p_answer like 'ERR % {%' then substr(p_answer, strpos(p_answer, '{'))::jsonb end as d) x
$$;
-- one component of a composition: item, quantity, unit, waste, variant
create function pg_temp.part(p_item int, p_quantity text, p_unit text, p_waste text default '0', p_variant int default null)
returns jsonb language sql immutable as $$
  select jsonb_build_object('item_id', pg_temp.u(p_item), 'variant_id', case when p_variant is not null then pg_temp.u(p_variant) end,
                            'quantity', p_quantity, 'unit', p_unit, 'waste_percent', p_waste)
$$;
-- user n saves the composition of an item, read at a revision, under request r
create function pg_temp.save(n int, p_item int, p_read int, r int, p_parts jsonb, p_variant int default null) returns text language sql as $$
  select pg_temp.run_as(n, format('select public.save_item_composition_v1(%L, %L, %L, %s, %L, %L)', pg_temp.u(101), pg_temp.u(p_item),
    case when p_variant is not null then pg_temp.u(p_variant) end, p_read, pg_temp.u(9000 + r), p_parts))
$$;
-- what a quantity of an item takes, as name quantity, by name, with the revision used
create function pg_temp.parts(p_item int, p_quantity numeric, p_variant int default null) returns text language sql as $$
  select string_agg(s.name || coalesce('/' || v.canonical, '') || ' ' || p.quantity, ', ' order by s.name collate "C", v.canonical)
         || ' @' || coalesce(max(p.composition_revision)::text, '-')
    from public.item_parts_of(pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end, p_quantity) p
    join public.services s on s.id = p.item_id left join public.item_variants v on v.id = p.variant_id
$$;
-- what user n reads as enough for, per composition of an item
create function pg_temp.enough(n int, p_item int) returns text language sql as $$
  select case when a like 'ERR%' then pg_temp.told(a)
              else (select string_agg(coalesce(e ->> 'enough_for', '-'), ' ' order by e ->> 'variant_id' nulls first)
                      from jsonb_array_elements(a::jsonb) e) end
    from pg_temp.run_as(n, format('select public.item_compositions_v1(%L, %L)', pg_temp.u(101), pg_temp.u(p_item))) a
$$;
create function pg_temp.switch(p_key text, p_on boolean) returns void language sql as $$
  update public.workspaces set feature_flags = feature_flags || jsonb_build_object(p_key, p_on) where id = pg_temp.u(101)
$$;
-- puts a quantity of an item on the shelf of business 101
create function pg_temp.stock(p_item int, p_quantity numeric, p_variant int default null) returns void language sql as $$
  insert into public.stock_balances (workspace_id, item_id, variant_id, location_id, quantity)
  values (pg_temp.u(101), pg_temp.u(p_item), case when p_variant is not null then pg_temp.u(p_variant) end, pg_temp.u(601), p_quantity)
$$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'composition' || n || '@example.test', '', now(), now(), now() from generate_series(1, 4) n;
-- 1 the owner of business 101; 2 a coworker there without any right; 3 an administrator there who edits items and does not
-- see the stock; 4 the owner of business 102
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
select pg_temp.u(100 + n), 'Composition ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(case n when 1 then 1 else 4 end),
       '{"services": true, "stockManagement": true, "stockTakeOut": true, "stockRecipes": true}',
       '{"admin": ["manageServices"]}' from generate_series(1, 2) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at)
values (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
       (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01'),
       (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active', '2026-01-01'),
       (pg_temp.u(204), pg_temp.u(102), pg_temp.u(4), true, true, 'active', '2026-01-01');
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'sack', 'Sack', 'mass', 1, 1) on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable) values
  (pg_temp.u(401), pg_temp.u(101), 'Dish', 1500, true, 'piece', 'none', true),
  (pg_temp.u(402), pg_temp.u(101), 'Flour', 100, true, 'kg', 'none', true),
  (pg_temp.u(403), pg_temp.u(101), 'Egg', 50, true, 'piece', 'none', true),
  (pg_temp.u(404), pg_temp.u(101), 'Dough', 0, true, 'kg', 'none', true),
  (pg_temp.u(405), pg_temp.u(101), 'Menu', 2500, true, 'piece', 'none', true),
  (pg_temp.u(406), pg_temp.u(101), 'Cooking lesson', 9000, true, 'piece', 'none', false),
  (pg_temp.u(407), pg_temp.u(101), 'Shirt', 2000, true, 'piece', 'none', true),
  (pg_temp.u(408), pg_temp.u(101), 'Gift box', 3000, true, 'piece', 'none', true),
  (pg_temp.u(409), pg_temp.u(102), 'Their flour', 100, true, 'kg', 'none', true),
  (pg_temp.u(410), pg_temp.u(101), 'Glass of wine', 600, true, 'piece', 'none', true),
  (pg_temp.u(411), pg_temp.u(101), 'Wine', 0, true, 'piece', 'none', true);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den) values
  (pg_temp.u(101), pg_temp.u(402), 'sack', 25, 1), (pg_temp.u(101), pg_temp.u(411), 'sack', 1, 3);
insert into public.item_variants (id, workspace_id, item_id, canonical) values
  (pg_temp.u(501), pg_temp.u(101), pg_temp.u(407), 'size:m'), (pg_temp.u(502), pg_temp.u(101), pg_temp.u(407), 'size:l'),
  (pg_temp.u(503), pg_temp.u(101), pg_temp.u(408), 'size:big'), (pg_temp.u(504), pg_temp.u(101), pg_temp.u(408), 'size:small');
insert into public.stock_locations (id, workspace_id, kind, code, name) values (pg_temp.u(601), pg_temp.u(101), 'site', 'COMP-1', 'Shelf');

-- ── a dish ──
select is(pg_temp.parts(401, 5), 'Dish 5.000000 @-', 'an item without a composition answers itself');
select is(pg_temp.told(pg_temp.save(1, 401, 0, 1, jsonb_build_array(pg_temp.part(402, '0.2', 'kg', '10')))), 'ok', 'a dish is made of flour');
select is(pg_temp.parts(401, 5), 'Flour 1.100000 @1', '5 dishes of 0.2 kg with 10 % waste take 1.1 kg');
select is((select valid_from from public.item_compositions where item_id = pg_temp.u(401)), public.workspace_today(pg_temp.u(101)),
  'the revision counts from the business''s today');
select is(pg_temp.save(1, 401, 0, 1, jsonb_build_array(pg_temp.part(402, '0.2', 'kg', '10')))::jsonb ->> 'replayed', 'true',
  'the same request twice writes one revision');
select is((select count(*)::int from public.item_compositions where item_id = pg_temp.u(401)), 1, 'and no second one');
select is(pg_temp.told(pg_temp.save(1, 401, 0, 2, jsonb_build_array(pg_temp.part(403, '1', 'piece')))), 'DKG10',
  'a save on an older revision is refused');
select is(pg_temp.told(pg_temp.save(1, 401, 1, 3, jsonb_build_array(pg_temp.part(402, '0.25', 'kg'), pg_temp.part(403, '2', 'piece')))), 'ok',
  'the recipe changes');
select is((select string_agg(c.revision || ' ' || p.quantity::real || ' ' || p.unit || ' ' || p.waste_percent::real, ', ' order by c.revision, p.position)
             from public.item_compositions c join public.item_composition_parts p on p.composition_id = c.id
            where c.item_id = pg_temp.u(401)), '1 0.2 kg 10, 2 0.25 kg 0, 2 2 piece 0', 'the older revision is as it was');
select throws_ok($$update public.item_composition_parts set quantity = 9$$, 'DKG08', null, 'a component of a revision is never edited');
select throws_ok($$update public.item_compositions set valid_from = '2020-01-01'$$, 'DKG08', null, 'nor a revision');
select throws_ok($$delete from public.item_compositions$$, 'DKG08', null, 'nor deleted');
select throws_ok(format('delete from public.services where id = %L', pg_temp.u(403)), '23503', null, 'an item another one is made of stays');

-- ── what is refused ──
select is(pg_temp.told(pg_temp.save(1, 401, 2, 10, jsonb_build_array(pg_temp.part(401, '1', 'piece')))),
  'DKG11 parts[0].item_id composition_inside_itself', 'an item inside itself');
do $f$ begin
  perform pg_temp.save(1, 404, 0, 11, jsonb_build_array(pg_temp.part(402, '1', 'kg')));
  perform pg_temp.save(1, 405, 0, 12, jsonb_build_array(pg_temp.part(401, '2', 'piece'), pg_temp.part(404, '0.5', 'kg')));
end $f$;
select is(pg_temp.told(pg_temp.save(1, 401, 2, 13, jsonb_build_array(pg_temp.part(402, '1', 'kg'), pg_temp.part(405, '1', 'piece')))),
  'DKG11 parts[1].item_id composition_inside_itself', 'an item inside itself through another one');
do $f$ begin perform pg_temp.save(1, 408, 0, 14, jsonb_build_array(pg_temp.part(405, '1', 'piece'))); end $f$;
select is(pg_temp.told(pg_temp.save(1, 401, 2, 15, jsonb_build_array(pg_temp.part(408, '1', 'piece', '0', 503)))),
  'DKG11 parts[0].item_id composition_inside_itself', 'and over two levels');
select is(pg_temp.told(pg_temp.save(1, 401, 2, 16, jsonb_build_array(pg_temp.part(402, '1', 'litre')))),
  'DKG11 parts[0].unit composition_unit_factor', 'a unit without a factor to the inventory unit');
select is(pg_temp.told(pg_temp.save(1, 401, 2, 17, jsonb_build_array(pg_temp.part(406, '1', 'piece')))),
  'DKG11 parts[0].item_id composition_service', 'a service');
select is(pg_temp.told(pg_temp.save(1, 401, 2, 18, jsonb_build_array(pg_temp.part(409, '1', 'kg')))),
  'DKG11 parts[0].item_id item_foreign', 'an item of another business');
select is(string_agg(pg_temp.told(pg_temp.save(1, 401, 2, 20 + n::int, jsonb_build_array(pg_temp.part(402, q, 'kg')))), ' | ' order by n),
  'DKG11 parts[0].quantity composition_quantity | DKG11 parts[0].quantity composition_quantity | DKG11 parts[0].quantity composition_quantity',
  'a quantity of nothing, below it or that is no number') from unnest(array['0', '-1', 'NaN']) with ordinality as t(q, n);
select is(string_agg(pg_temp.told(pg_temp.save(1, 401, 2, 30 + n::int, jsonb_build_array(pg_temp.part(402, '1', 'kg', q)))), ' | ' order by n),
  'DKG11 parts[0].waste_percent composition_waste | DKG11 parts[0].waste_percent composition_waste | DKG11 parts[0].waste_percent composition_waste',
  'waste below nothing, of everything or that is no number') from unnest(array['-1', '100', 'NaN']) with ordinality as t(q, n);
select is(pg_temp.told(pg_temp.save(1, 401, 2, 40, jsonb_build_array(pg_temp.part(407, '1', 'piece')))),
  'DKG11 parts[0].variant_id variant_required', 'goods with variants are named with one');
select is(pg_temp.told(pg_temp.save(1, 401, 2, 41, jsonb_build_array(pg_temp.part(402, '1', 'kg', '0', 501)))),
  'DKG11 parts[0].variant_id variant_unknown', 'a variant of another item');
select is(pg_temp.told(pg_temp.save(1, 406, 0, 42, jsonb_build_array(pg_temp.part(402, '1', 'kg')))),
  'DKG11 item_id item_not_stocked', 'a service is made of nothing');
select is(pg_temp.told(pg_temp.save(1, 403, 0, 43, '[]')), 'DKG11 parts malformed', 'there is nothing to take away');
do $f$ begin perform pg_temp.stock(403, 12); end $f$;
select is(pg_temp.save(1, 403, 0, 44, jsonb_build_array(pg_temp.part(402, '1', 'kg'))) like
  'ERR DKG11 %"unit": "piece"%"field": "item_id"%"reason": "composition_has_stock"%"quantity": "12"%', true, 'an item with stock of its own, with how much');
select is(pg_temp.save(3, 403, 0, 45, jsonb_build_array(pg_temp.part(402, '1', 'kg'))) not like '%12%', true,
  'who may not see the stock is not told how much');
select is((select max(revision) from public.item_compositions where item_id = pg_temp.u(401)), 2, 'none of them wrote anything');

-- ── who may ──
select is(pg_temp.told(pg_temp.save(2, 401, 2, 50, '[]')), 'DKN01', 'a member without the right does not save');
select is(pg_temp.told(pg_temp.save(4, 401, 2, 51, '[]')), 'DKN01', 'nor does somebody of another business');
select is(pg_temp.enough(2, 401) || ' ' || pg_temp.enough(4, 401), 'DKN01 DKN01', 'and neither reads it');
select is(pg_temp.told(pg_temp.save(3, 410, 0, 52, jsonb_build_array(pg_temp.part(411, '1', 'sack')))), 'ok', 'who edits items may');
select is(has_function_privilege('authenticated', 'public.item_parts_of(uuid, uuid, numeric)', 'execute')
       or has_function_privilege('anon', 'public.item_parts_of(uuid, uuid, numeric)', 'execute'), false, 'item_parts_of is the server''s own');

-- ── taken apart ──
select is(pg_temp.parts(405, 2), 'Egg 8.000000, Flour 2.000000 @1',
  'a menu is taken apart down to the goods; flour in the dish and in the dough is one row');
select is(pg_temp.parts(410, 1) || ' ' || pg_temp.parts(410, 3), 'Wine 0.333333 @1 Wine 1.000000 @1', 'a third of a bottle, and three of them');
select is(pg_temp.told(pg_temp.save(1, 408, 0, 60, jsonb_build_array(pg_temp.part(407, '1', 'piece', '0', 502), pg_temp.part(402, '1', 'sack')), 503)), 'ok',
  'a variant has a composition of its own');
select is(pg_temp.parts(408, 1, 503) || ' ' || pg_temp.parts(408, 1, 504), 'Flour 25.000000, Shirt/size:l 1.000000 @1 Egg 4.000000, Flour 1.000000 @1',
  'the other one takes the item''s');

-- ── enough for ──
do $f$ begin perform pg_temp.stock(402, 3.6); perform pg_temp.stock(411, 2); perform pg_temp.stock(407, 5, 501); end $f$;
select is(pg_temp.enough(1, 401), '6', '12 eggs and 3.6 kg of flour are enough for 6 dishes: the eggs run out first');
select is(pg_temp.enough(1, 405), '3', 'and for 3 menus');
select is(pg_temp.enough(1, 410), '6', 'two bottles are six thirds, not five');
select is(pg_temp.enough(1, 408), '3 0', 'the variant''s own component has none: the stock of another size does not count');
select is(pg_temp.enough(3, 401), '-', 'who may not see the stock reads the composition without it');
do $f$ begin delete from public.item_units where item_id = pg_temp.u(411); end $f$;
select is(pg_temp.enough(1, 410), '-', 'a unit that lost its factor says nothing instead of failing the page');

-- ── once in a list, and five levels ──
select is(pg_temp.told(pg_temp.save(1, 401, 2, 80, jsonb_build_array(pg_temp.part(402, '1', 'kg'), pg_temp.part(403, '1', 'piece'),
  pg_temp.part(402, '2', 'sack')))), 'DKG11 parts[2].item_id composition_twice', 'a component stands once in a list');
select is(pg_temp.told(pg_temp.save(1, 401, 2, 81, jsonb_build_array(pg_temp.part(407, '1', 'piece', '0', 501),
  pg_temp.part(407, '1', 'piece', '0', 502)))), 'ok', 'two variants of an item are two components');
-- 420 to 426: each to be made of the next
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
select pg_temp.u(n), pg_temp.u(101), 'Level ' || n, 0, true, 'piece', 'none', true from generate_series(420, 426) n;
select is((select string_agg(pg_temp.told(pg_temp.save(1, n, 0, n, jsonb_build_array(pg_temp.part(n + 1, '2', 'piece')))), ' ' order by n)
             from generate_series(421, 425) n), 'ok ok ok ok ok', 'five levels are written from the top down');
select is(pg_temp.parts(421, 1), 'Level 426 32.000000 @1', 'and taken apart to the last one');
select is(pg_temp.save(1, 426, 0, 82, jsonb_build_array(pg_temp.part(402, '1', 'kg'))) like
  'ERR DKG11 %"field": "parts[0].item_id"%"levels": 5%"reason": "composition_depth"%', true, 'a sixth level at the bottom is refused, with how many there may be');
select is(pg_temp.told(pg_temp.save(1, 420, 0, 83, jsonb_build_array(pg_temp.part(402, '1', 'kg'), pg_temp.part(421, '1', 'piece')))),
  'DKG11 parts[1].item_id composition_depth', 'and one at the top');
select is(pg_temp.told(pg_temp.save(1, 420, 0, 84, jsonb_build_array(pg_temp.part(422, '3', 'piece'), pg_temp.part(424, '1', 'piece')))), 'ok',
  'an item may use another one at two of its levels');
select is(pg_temp.parts(420, 1), 'Level 426 52.000000 @1', 'what is reached over two ways is one row with the sum: 3 times 16 and 4');
-- 5 levels of 30 items, each made of all 30 of the next, under one item: 30 to the power of 5 ways, and 151 different items
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable)
select pg_temp.u(1000 + n), pg_temp.u(101), 'Wide ' || n, 0, true, 'piece', 'none', true from generate_series(29, 179) n;
insert into public.item_compositions (id, workspace_id, item_id, revision, valid_from)
select pg_temp.u(2000 + n), pg_temp.u(101), pg_temp.u(1000 + n), 1, '2026-01-01' from generate_series(29, 149) n;
insert into public.item_composition_parts (workspace_id, composition_id, position, component_item_id, quantity, unit)
select pg_temp.u(101), pg_temp.u(2000 + n), p, pg_temp.u(1000 + (n / 30 + 1) * 30 + p), 1, 'piece'
  from generate_series(29, 149) n, generate_series(0, 29) p;
set local statement_timeout = '5s';
do $f$
declare v_from timestamptz := clock_timestamp(); v text;
begin
  select count(*) || ' ' || min(quantity) || ' ' || max(quantity) into v from public.item_parts_of(pg_temp.u(1029), null, 1);
  perform set_config('wide.sum', v, true), set_config('wide.fast', (clock_timestamp() - v_from < interval '1 second')::text, true);
end $f$;
set local statement_timeout = 0;
select is(current_setting('wide.sum'), '30 810000.000000 810000.000000', 'a wide composition is added up level by level');
select is(current_setting('wide.fast'), 'true', 'in under a second');
do $f$ begin perform pg_temp.save(1, 401, 3, 85, jsonb_build_array(pg_temp.part(402, '1', 'kg'))); end $f$;

-- ── taken away, and switched off ──
select is(pg_temp.told(pg_temp.save(1, 401, 4, 70, '[]')), 'ok', 'a composition is taken away by a revision without components');
select is(pg_temp.parts(401, 5) || ' ' || (select count(*) from public.item_compositions where item_id = pg_temp.u(401)), 'Dish 5.000000 @- 5',
  'the item is an ordinary one again, and its revisions stay');
do $f$ begin perform pg_temp.switch('stockRecipes', false); end $f$;
select is(pg_temp.told(pg_temp.save(1, 401, 5, 71, jsonb_build_array(pg_temp.part(402, '1', 'kg')))), 'DKG01 stockRecipes', 'switched off, saving is refused');
select is(pg_temp.enough(1, 405), 'DKG01 stockRecipes', 'and so is reading');
select is((select count(*)::int from public.item_compositions where item_id = pg_temp.u(405)), 1, 'what was written stays');
select is(pg_temp.run_as(1, format('select public.feature_records_v1(%L, array[''stockRecipes''])', pg_temp.u(101)))::jsonb,
  jsonb_build_array(jsonb_build_object('feature', 'stockRecipes', 'records',
    (select count(distinct (item_id, variant_id)) from public.item_compositions where workspace_id = pg_temp.u(101)))),
  'and the question before the switch says how many stay: each composition once, however often it was changed');
select is(pg_temp.run_as(4, format('select public.feature_records_v1(%L, array[''stockRecipes''])', pg_temp.u(102)))::jsonb, '[]'::jsonb,
  'another business has none of them');

select * from finish();
rollback;
