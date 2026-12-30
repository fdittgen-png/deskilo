-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Forty variants of a shirt with their codes in one call: all of them or none, once or not at all, and the shirt is not on sale before.
-- Then what keeps a code at its variant when the settings are saved, also by an app that does not send the variant. Rolled back.
begin;
select plan(27);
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
create or replace function pg_temp.shirt() returns uuid language sql stable as $f$
  select id from public.services where workspace_id = pg_temp.u(101) and name = 'Shirt'
$f$;
-- the variants save of the shirt, as user p_user
create or replace function pg_temp.save(p_req int, p_rev int, p_body jsonb, p_user int default 1, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.save_item_variants_v1(%L, %L, %s, %L, %L::jsonb)::text',
    pg_temp.u(p_ws), pg_temp.shirt(), p_rev, pg_temp.u(p_req), p_body))
$f$;
create or replace function pg_temp.settings(p_req int, p_rev int, p_body jsonb) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(1), format('select public.save_stock_item_v1(%L, %L, %s, %L, %L::jsonb)::text',
    pg_temp.u(101), pg_temp.shirt(), p_rev, pg_temp.u(p_req), p_body))
$f$;
-- 4 colours, 5 sizes and 2 cloths, each with the code that says its three values; p_last is the code of the last one
create or replace function pg_temp.forty(p_last text) returns jsonb language sql as $f$
  select jsonb_agg(jsonb_build_object('values', jsonb_build_object(pg_temp.u(401), pg_temp.u(410 + a), pg_temp.u(402), pg_temp.u(420 + b), pg_temp.u(403), pg_temp.u(430 + c)),
      'price_cents', case when b = 5 then 2500 end, 'active', true,
      'codes', jsonb_build_array(jsonb_build_object('code', case when a = 4 and b = 5 and c = 2 then p_last else format('K-%s-%s-%s', a, b, c) end, 'kind', 'own', 'unit', null)))
    order by a, b, c) from generate_series(1, 4) a, generate_series(1, 5) b, generate_series(1, 2) c
$f$;
-- the variants as they are stored, as a form sends them back; p_codes false is an app that knows no codes here
create or replace function pg_temp.stored(p_codes boolean) returns jsonb language sql as $f$
  select jsonb_agg(jsonb_build_object('id', v.id, 'values', (select jsonb_object_agg(x.dimension_id, x.value_id) from public.item_variant_values x where x.variant_id = v.id),
      'price_cents', v.price_cents, 'active', v.active) || case when p_codes then jsonb_build_object('codes',
      coalesce((select jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit)) from public.item_codes c where c.variant_id = v.id), '[]')) else '{}' end order by v.canonical)
    from public.item_variants v where v.item_id = pg_temp.shirt()
$f$;
-- how many codes stand at the variant whose values they say
create or replace function pg_temp.right_codes() returns bigint language sql as $f$
  select count(*) from public.item_codes c where c.item_id = pg_temp.shirt() and c.code = (
    select 'K-' || string_agg((right(x.value_id::text, 3)::int % 10)::text, '-' order by x.dimension_id) from public.item_variant_values x where x.variant_id = c.variant_id)
$f$;
create or replace function pg_temp.state() returns text language sql as $f$
  select format('%s items, %s variants, %s codes, revision %s, on sale %s', (select count(*) from public.services where workspace_id = pg_temp.u(101) and name = 'Shirt'),
    (select count(*) from public.item_variants v where v.item_id = s.id), (select count(*) from public.item_codes c where c.item_id = s.id), s.stock_revision, s.sellable)
    from public.services s where s.id = pg_temp.shirt()
$f$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sizes-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Shirts', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "stockManagement": true}', '{}'),
  (pg_temp.u(102), 'Elsewhere', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(2), 'vat_registered', '{"services": true, "invoicing": true, "standaloneInvoicing": true, "stockManagement": true}', '{}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'), (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, category, is_default, group_key) values (pg_temp.u(801), pg_temp.u(101), 'Standard', 20, 'S', true, 'standard');
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (pg_temp.u(101), 'piece', 'piece', 'package', 1, 1) on conflict do nothing;
insert into public.services (id, workspace_id, name, price_cents, active, stockable, sellable, inventory_unit) values (pg_temp.u(301), pg_temp.u(101), 'Water', 200, true, true, true, 'piece');
insert into public.item_codes (workspace_id, item_id, code, kind) values (pg_temp.u(101), pg_temp.u(301), 'TAKEN', 'own');
insert into public.item_variants (id, workspace_id, item_id, canonical) values (pg_temp.u(601), pg_temp.u(101), pg_temp.u(301), 'other');
insert into public.item_dimensions (id, workspace_id, name) values (pg_temp.u(401), pg_temp.u(101), 'Colour'), (pg_temp.u(402), pg_temp.u(101), 'Size'), (pg_temp.u(403), pg_temp.u(101), 'Cloth'), (pg_temp.u(404), pg_temp.u(102), 'Colour');
insert into public.item_dimension_values (id, workspace_id, dimension_id, label)
select pg_temp.u(400 + d * 10 + n), pg_temp.u(101), pg_temp.u(400 + d), 'v' || n from generate_series(1, 3) d, generate_series(1, 6) n
union all select pg_temp.u(441), pg_temp.u(102), pg_temp.u(404), 'v1';

select ok(pg_temp.run_as(pg_temp.u(1), format('select public.create_stock_item_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(700),
  '{"name": "Shirt", "price_cents": 0, "inventory_unit": "piece", "sellable": false}')) not like 'ERR%', 'the shirt is made, not on sale yet');
select is(pg_temp.state(), '1 items, 0 variants, 0 codes, revision 2, on sale f', 'it has no variants');
select ok(pg_temp.save(701, 2, pg_temp.forty('TAKEN')) like 'ERR DKG11%' and pg_temp.save(701, 2, pg_temp.forty('TAKEN')) like '%"variants[39].codes[0].code"%'
  and pg_temp.save(701, 2, pg_temp.forty('TAKEN')) like '%"Water"%', 'the last code belongs to the water: the refusal names that line and that item');
select is(pg_temp.state(), '1 items, 0 variants, 0 codes, revision 2, on sale f', 'nothing of the forty is stored, and the shirt is not on sale');
select is(pg_temp.save(702, 2, pg_temp.forty('K-4-5-2'))::jsonb ->> 'revision', '3', 'repaired, all forty are saved');
select is(pg_temp.save(702, 2, pg_temp.forty('K-4-5-2'))::jsonb ->> 'replayed', 'true', 'the answer was lost: the same request again is answered, not done again');
select is(pg_temp.state(), '1 items, 40 variants, 40 codes, revision 3, on sale f', 'one shirt, forty variants, not on sale yet');
select is(pg_temp.right_codes(), 40::bigint, 'each code stands at its variant');
select is((select count(*) from public.item_variants where item_id = pg_temp.shirt() and price_cents = 2500), 8::bigint, 'the prices of their own are there, the rest costs what the item costs');
select is(pg_temp.settings(703, 3, '{"sellable": true, "codes": [{"code": "SHIRT", "kind": "own"}], "variant_codes": "kept"}')::jsonb ->> 'revision', '4', 'the settings are saved with the code of the item alone');
select is(pg_temp.state() || ' ' || pg_temp.right_codes(), '1 items, 40 variants, 41 codes, revision 4, on sale t 40', 'on sale, and every variant kept its code');
select ok(pg_temp.settings(704, 4, '{"codes": [{"code": "SHIRT", "kind": "own"}, {"code": "K-1-1-1", "kind": "own"}], "variant_codes": "kept"}') like '%"codes[1].code"%', 'a code one of the variants has is refused for the item, at its line');
select is(pg_temp.settings(705, 4, jsonb_build_object('codes', (select jsonb_agg(jsonb_build_object('code', c.code, 'kind', c.kind, 'unit', c.unit)) from public.item_codes c where c.item_id = pg_temp.shirt())))::jsonb ->> 'revision', '5',
  'an app of the last release sends every code and no variant');
select is(pg_temp.right_codes(), 40::bigint, 'no variant lost its code by that');
select is(pg_temp.save(706, 5, pg_temp.stored(false))::jsonb ->> 'revision', '6', 'the same app saves the variants without codes');
select is(pg_temp.right_codes(), 40::bigint, 'nor by that');
select ok(pg_temp.save(707, 5, pg_temp.stored(true)) like 'ERR DKG10%', 'somebody else changed the shirt meanwhile: nothing is written over');
select set_config('t.ids', (select string_agg(id::text, ',' order by canonical) from public.item_variants where item_id = pg_temp.shirt()), true);
select is(pg_temp.save(708, 6, pg_temp.stored(true) || jsonb_build_array(jsonb_build_object('values', jsonb_build_object(pg_temp.u(401), pg_temp.u(415), pg_temp.u(402), pg_temp.u(421), pg_temp.u(403), pg_temp.u(431)),
  'codes', '[{"code": "K-5-1-1", "kind": "own"}]'::jsonb)))::jsonb ->> 'revision', '7', 'a fifth colour adds its one combination');
select is((select string_agg(id::text, ',' order by canonical) from public.item_variants where item_id = pg_temp.shirt() and canonical not like '%000000000415%') || ' ' || pg_temp.right_codes(),
  current_setting('t.ids') || ' 41', 'the forty keep their ids and their codes');
select is(pg_temp.save(709, 7, (select jsonb_agg(case t.n when 1 then jsonb_set(t.e, '{codes}', pg_temp.stored(true) -> 1 -> 'codes') when 2 then jsonb_set(t.e, '{codes}', pg_temp.stored(true) -> 0 -> 'codes') else t.e end order by t.n)
  from jsonb_array_elements(pg_temp.stored(true)) with ordinality t(e, n)))::jsonb ->> 'revision', '8', 'two variants change their codes with each other');
select is(pg_temp.right_codes(), 39::bigint, 'and both have the other one now');
select ok(pg_temp.save(710, 8, jsonb_set(pg_temp.stored(true), '{3,codes}', '[{"code": "SHIRT", "kind": "own"}]')) like '%"variants[3].codes[0].code"%', 'the code of the item itself is taken for its variants');
select ok(pg_temp.save(711, 8, jsonb_set(pg_temp.stored(true), '{0,id}', to_jsonb(pg_temp.u(601)))) like '%variant_unknown%', 'a variant of another item is not one of this one');
select ok(pg_temp.save(712, 8, jsonb_build_array(jsonb_build_object('values', jsonb_build_object(pg_temp.u(404), pg_temp.u(441))))) like '%value_foreign%', 'nor is a colour of another business one of this one');
select ok(pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(713), format('[{"item_id": "%s", "quantity": "3", "unit": "piece", "from": "%s", "to": "%s", "variant_id": "%s"}]',
  pg_temp.shirt(), (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier' limit 1), (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN'), pg_temp.stored(false) -> 2 ->> 'id'), 'receipt')) not like 'ERR%', 'three of the third one arrive');
select is((regexp_replace(pg_temp.save(714, 8, jsonb_set(jsonb_set(pg_temp.stored(true), '{1,active}', 'false'), '{2,active}', 'false')), '^ERR \w+ ', ''))::jsonb - 'message', '{"field": "variants", "reason": "variant_has_stock", "at": "variants[2].active"}'::jsonb,
  'what is in stock is not switched off, and the refusal says which line it is');
select ok(pg_temp.save(715, 8, pg_temp.stored(true), 3) like 'ERR%', 'whoever may not change the stock saves no variants');
select * from finish();
rollback;
