-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4546 (1030): an item states its sale, purchase and receive units itself, with or without item groups. One write sets, changes or
-- gives back the blocks (item_units_save_v1); null follows the group live; a unit that is not the business's, one that converts to the
-- inventory unit in no way, a half factor and a price outside the sale block are refused; whoever may not configure the stock cannot;
-- a stale revision is refused and a retry is the same answer; a group's change reaches the item that holds none and not the one with its
-- own; a service takes a sale unit; the unit an older editor flags becomes the item's own. Rolled back.
begin;
select plan(18);

create function pg_temp.u(n int) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-00004546' || lpad(n::text, 4, '0'))::uuid;
$$;
create function pg_temp.run_as(n int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(n), 'role', 'authenticated', 'aal', 'aal2')::text, true);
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
create function pg_temp.rev(p_item int) returns int language sql stable as $f$
  select stock_revision from public.services where id = pg_temp.u(p_item)
$f$;
-- item_units_save_v1 as a user at the item's current revision (or a given one); its answer is the JSON, or ERR sqlstate detail
create function pg_temp.save(p_user int, p_item int, p_units jsonb, p_rev int default null, p_req uuid default gen_random_uuid()) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.item_units_save_v1(%L, %L, %L, %s, %L::jsonb)::text',
    pg_temp.u(101), p_req, pg_temp.u(p_item), coalesce(p_rev, pg_temp.rev(p_item)), p_units))
$f$;
create function pg_temp.eff(p_item int, p_param text) returns text language sql stable as $f$
  select coalesce(e -> 'parameters' -> p_param ->> 'value', 'null') || '|' || (e -> 'parameters' -> p_param ->> 'source')
    from (select public.item_effective_core(pg_temp.u(p_item)) e) x
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'units4546' || n || '@example.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags) values
  (pg_temp.u(101), 'Units 4546', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), '{"services": true, "stockManagement": true, "unitsOfMeasure": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status, joined_at) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active', '2026-01-01'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active', '2026-01-01');
insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values
  (pg_temp.u(101), 'box', 'Box', 'count', 1, 1) on conflict do nothing;
-- a group that sells in grams; item 301 is in it and holds none, item 302 is in it with its own
insert into public.item_groups (id, workspace_id, name, default_sale_unit, default_sale_factor_num, default_sale_factor_den)
  values (pg_temp.u(501), pg_temp.u(101), 'Beans', 'g', 1, 1000);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, stockable, tracking, group_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Beans A', 1000, true, 'kg', true, 'none', pg_temp.u(501)),
  (pg_temp.u(302), pg_temp.u(101), 'Beans B', 1000, true, 'kg', true, 'none', pg_temp.u(501)),
  (pg_temp.u(303), pg_temp.u(101), 'Mugs', 500, true, 'piece', true, 'none', null),
  (pg_temp.u(304), pg_temp.u(101), 'Coaching', 5000, true, 'piece', false, 'none', null);
insert into public.item_units (workspace_id, item_id, unit, factor_num, factor_den, default_sale, price_cents)
  values (pg_temp.u(101), pg_temp.u(303), 'box', 12, 1, false, null);

-- ── an item with no group states its own ──
select ok(pg_temp.save(1, 303, '{"sale": {"unit": "box", "factor_num": 12, "factor_den": 1, "price_cents": 5400}, "purchase": {"unit": "box"}}') like '{%',
  'an item with no group sets its sale and purchase unit in one write');
select is(pg_temp.eff(303, 'default_sale_unit'), 'box|item', 'and its own value is in force');
select is((select default_sale_price_cents::text || '|' || default_sale_factor_num::text from public.services where id = pg_temp.u(303)), '5400|12', 'with its factor and price');
select is(pg_temp.save(2, 303, '{"sale": {"unit": "box"}}'), 'ERR DKN01', 'whoever may not configure the stock cannot');
select is(pg_temp.save(1, 303, '{"sale": {"unit": "nowhere"}}'), 'ERR DKG11 {"field": "sale.unit", "reason": "unit_unknown"}', 'a unit that is not the business''s is refused');
select is(pg_temp.save(1, 303, '{"sale": {"unit": "kg"}}'), 'ERR DKG02 unit_not_convertible', 'a unit that converts to the inventory unit in no way is refused');
select is(pg_temp.save(1, 303, '{"sale": {"unit": "box", "factor_num": 12}}'), 'ERR DKG11 {"field": "sale.factor", "reason": "factor_invalid"}', 'a half factor is refused');
select is(pg_temp.save(1, 303, '{"purchase": {"unit": "box", "price_cents": 100}}'), 'ERR DKG11 {"field": "purchase.price", "reason": "price_invalid"}', 'a price belongs to the sale block');
select is(pg_temp.save(1, 303, '{"sale": {"unit": "box"}}', 1), 'ERR DKG10', 'a stale revision is refused');
select set_config('t.rev', pg_temp.rev(303)::text, false);
select set_config('t.first', pg_temp.save(1, 303, '{"receive": {"unit": "box"}}', current_setting('t.rev')::int, pg_temp.u(900)), false);
select is(pg_temp.save(1, 303, '{"receive": {"unit": "box"}}', current_setting('t.rev')::int, pg_temp.u(900)), current_setting('t.first'), 'a retry of the same request answers the first, though the item has moved on');

-- ── the group's value follows live; an item's own does not ──
select is(pg_temp.eff(301, 'default_sale_unit'), 'g|group', 'an item that holds none reads its group''s sale unit');
select ok(pg_temp.save(1, 302, '{"sale": {"unit": "g", "factor_num": 1, "factor_den": 500}}') like '{%', 'another item of the group states its own');
update public.item_groups set default_sale_unit = 'kg', default_sale_factor_num = 1000, default_sale_factor_den = 1 where id = pg_temp.u(501);
select is(pg_temp.eff(301, 'default_sale_unit') || ' ' || pg_temp.eff(302, 'default_sale_unit'), 'kg|group g|item', 'a change of the group reaches the item that holds none and leaves the one with its own');
select ok(pg_temp.save(1, 302, '{"sale": null}') like '{%', 'an item gives its own back to the group');
select is(pg_temp.eff(302, 'default_sale_unit'), 'kg|group', 'and follows it again');

-- ── a service takes a sale unit; an older editor's flag becomes the item's own ──
select ok(pg_temp.save(1, 304, '{"sale": {"unit": "h"}}') like '{%', 'a service takes a sale unit (hour, day, session)');
select ok(pg_temp.run_as(1, format('select (public.save_stock_item_v1(%L, %L, %s, gen_random_uuid(), %L::jsonb) ->> ''item_id'')', pg_temp.u(101), pg_temp.u(303), pg_temp.rev(303),
    '{"units": [{"unit": "box", "factor_num": 12, "factor_den": 1, "default_sale": true, "price_cents": 6000}]}')) ~ '^[0-9a-f-]{36}$', 'an older editor saves the item with a flagged unit');
select is((select default_sale_unit || ':' || default_sale_price_cents from public.services where id = pg_temp.u(303)), 'box:6000',
  'and the unit it flags as the default sale unit is the item''s own value');

select * from finish();
rollback;
