-- SPDX-License-Identifier: AGPL-3.0-or-later
-- An item without a price is never sold for nothing (1411): a sold item asks for its price and a typed 0 is one, an item that is only
-- bought has none, a file line without a price comes in as not for sale, a code in use names the item that has it, and what a
-- business buys already is marked as bought. Rolled back.
begin;
select plan(32);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1411%s', lpad(n::text, 8, '0'))::uuid $f$;
-- What a person gets for a statement: its answer, or the refusal as "ERR code detail".
create function pg_temp.run_as(p_user int, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', 'ERR ' || sqlstate, nullif(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
create function pg_temp.make(p_req int, p_item jsonb, p_user int default 1, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.create_stock_item_v1(%L, %L, %L)::text', pg_temp.u(p_ws), pg_temp.u(p_req),
    '{"inventory_unit": "piece"}'::jsonb || p_item)) $f$;
-- What became of an item: its price, then whether it is sold and bought.
create function pg_temp.item(p_name text, p_ws int default 101) returns text language sql volatile as $f$
  select string_agg(concat_ws(' ', price_cents, case when sellable then 'sold' end, case when purchasable then 'bought' end), ', ')
    from public.services where workspace_id = pg_temp.u(p_ws) and name = p_name $f$;
create function pg_temp.id(p_name text, p_ws int default 101) returns uuid language sql volatile as $f$
  select id from public.services where workspace_id = pg_temp.u(p_ws) and name = p_name $f$;
-- Saves the codes of an item, as the form does.
create function pg_temp.codes(p_req int, p_name text, p_codes text[], p_user int default 1, p_ws int default 101, p_as int default null) returns text language sql volatile as $f$
  select pg_temp.run_as(p_user, format('select public.save_stock_item_v1(%L, %L, %s, %L, %L)::text', pg_temp.u(coalesce(p_as, p_ws)), s.id, s.stock_revision, pg_temp.u(p_req),
    jsonb_build_object('codes', (select jsonb_agg(jsonb_build_object('code', c, 'kind', 'own')) from unnest(p_codes) c))))
    from public.services s where s.workspace_id = pg_temp.u(p_ws) and s.name = p_name $f$;
create function pg_temp.batch(p_hash text) returns uuid language sql volatile as $f$
  select id from public.take_on_batches where workspace_id = pg_temp.u(101) and sha256 = repeat(p_hash, 64) $f$;
create function pg_temp.call(p_step text, p_hash text) returns text language sql volatile as $f$
  select pg_temp.run_as(1, format('select public.take_on_%s_v1(%L, %L)::text', p_step, pg_temp.u(101), pg_temp.batch(p_hash))) $f$;
-- Hands a file over and has it checked: what the check answers.
create function pg_temp.checked(p_kind text, p_hash text, p_rows jsonb) returns jsonb language plpgsql as $f$
declare v text := pg_temp.run_as(1, format('select public.take_on_stage_v1(%L, %L, %L, %L, %L, %L::jsonb)::text',
    pg_temp.u(101), gen_random_uuid(), p_kind, 'file.csv', repeat(p_hash, 64), p_rows));
begin
  return case when v like 'ERR%' then to_jsonb(v) else pg_temp.call('check', p_hash)::jsonb end;
end $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'sold-bought-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
select pg_temp.u(100 + n), 'Sold and bought ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n),
       '{"stockManagement": true, "purchases": true, "supplyExpenses": true, "services": true}', '{}' from generate_series(1, 3) n;
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status)
select pg_temp.u(200 + n), pg_temp.u(100 + n), pg_temp.u(n), true, true, 'active' from generate_series(1, 3) n;
insert into public.stock_locations (workspace_id, kind, code, name) values (pg_temp.u(101), 'warehouse', 'MAIN', 'Main') on conflict do nothing;

-- ── a new item ──────────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.make(301, '{"name": "Tea"}'), 'ERR DKG33 {"field": "price_cents", "reason": "price_missing"}', 'an item that is sold is asked for its price');
select is(pg_temp.make(302, '{"name": "Tea", "price_cents": null, "sellable": true}'), 'ERR DKG33 {"field": "price_cents", "reason": "price_missing"}',
  'an empty price is no price');
select is(pg_temp.item('Tea'), null, 'and nothing is made');
select is(pg_temp.make(303, '{"name": "Tea", "price_cents": 450}') like '%"replayed": false%', true, 'an older app that says neither sold nor bought makes its item');
select is(pg_temp.item('Tea'), '450 sold bought', 'which is sold and bought');
select is(pg_temp.make(304, '{"name": "Water", "price_cents": 0}') like '%"replayed": false%', true, 'a typed 0 is a price');
select is(pg_temp.item('Water'), '0 sold bought', 'and the item is sold free of charge');
select is(pg_temp.make(305, '{"name": "Cleaner", "sellable": false}') like '%"replayed": false%', true, 'an item that is only bought needs no price');
select is(pg_temp.item('Cleaner'), '0 bought', 'and is not for sale');
select is(pg_temp.make(306, '{"name": "Tape", "sellable": false, "price_cents": 300}') like '%"replayed": false%', true, 'a price sent with an item that is not sold');
select is(pg_temp.item('Tape'), '0 bought', 'is not kept: nobody typed it for a sale');
select is(pg_temp.make(307, '{"name": "Honey", "price_cents": 700, "purchasable": false}') like '%"replayed": false%', true, 'an item made here');
select is(pg_temp.item('Honey'), '700 sold', 'is sold and not bought');
select is(pg_temp.make(308, '{"name": "Odd", "price_cents": 1, "sellable": "perhaps"}') like 'ERR DKG11 {"field": "sellable"%', true, 'neither yes nor no is refused');

-- the same request twice
select is(pg_temp.make(305, '{"name": "Cleaner", "sellable": false}') like '%"replayed": true%', true, 'the same request answers the item it made');
select is(pg_temp.item('Cleaner'), '0 bought', 'and makes no second one');
select is(pg_temp.make(305, '{"name": "Cleaner", "sellable": true, "price_cents": 1}') like 'ERR DKG07%', true, 'the same number for another item is refused');
select is(pg_temp.make(309, '{"name": "Foreign", "sellable": false}', 2) like 'ERR DKN01%', true, 'somebody of another business makes nothing here');

-- ── a code in use names its item ────────────────────────────────────────────────────────────────────────────
select is(pg_temp.codes(401, 'Tea', array['TEA-1']) like '%"replayed": false%', true, 'a code of an item');
select is(regexp_replace(pg_temp.codes(402, 'Water', array['W-1', 'TEA-1']), '^ERR DKG11 ', '')::jsonb,
  jsonb_build_object('field', 'codes[1].code', 'reason', 'code_duplicate', 'item_id', pg_temp.id('Tea'), 'item_name', 'Tea'),
  'refused for another one, with the item that has it');
select is(regexp_replace(pg_temp.make(403, '{"name": "Green tea", "price_cents": 500, "barcode": "TEA-1"}'), '^ERR DKG11 ', '')::jsonb ->> 'item_name', 'Tea',
  'a new item hears it too');
select is(pg_temp.codes(404, 'Water', array['W-1', 'W-1']), 'ERR DKG11 {"field": "codes[1].code", "reason": "code_duplicate"}', 'a code typed twice names no other item');
select is(pg_temp.codes(405, 'Water', array['TEA-1'], 2) like 'ERR DKN01%' and pg_temp.codes(405, 'Water', array['TEA-1'], 2) not like '%Tea%', true,
  'somebody of another business hears neither the code nor the item');
select is(pg_temp.make(406, '{"name": "Their tea", "price_cents": 400, "barcode": "TEA-1"}', 2, 102) like '%"replayed": false%', true, 'and takes the same code at home');

-- ── what a file brings ──────────────────────────────────────────────────────────────────────────────────────
create temp table told (step text, answer jsonb);
insert into told values ('items', pg_temp.checked('items', 'a', '[{"key": "1", "name": "Mug", "unit": "piece", "price": "4.50"},
  {"key": "2", "name": "Jar", "unit": "piece", "price": ""}, {"key": "3", "name": "Lid", "unit": "piece"}, {"key": "4", "name": "Bag", "unit": "piece", "price": "0"},
  {"key": "5", "name": "Box", "unit": "piece", "price": " "}, {"key": "6", "name": "Cap", "unit": "piece"}, {"key": "7", "name": "Bad", "unit": "no such"}]'));
select is((select answer -> 'not_for_sale' from told where step = 'items'), '{"count": 4, "names": ["Jar", "Lid", "Box"]}'::jsonb,
  'the check says how many lines come in as not for sale, with three names; a line that is refused is not counted');
insert into told values ('suppliers', pg_temp.checked('suppliers', 'b', '[{"key": "1", "name": "Mill"}]'));
select is((select answer ? 'not_for_sale' or jsonb_typeof(answer) <> 'object' from told where step = 'suppliers'), false, 'a file of suppliers says nothing of it');
do $$ begin perform pg_temp.call('apply', 'a'); end $$;
select is(concat_ws(', ', pg_temp.item('Mug'), pg_temp.item('Jar'), pg_temp.item('Bag')), '450 sold bought, 0 bought, 0 sold bought',
  'a line without a price is not for sale, one with 0 is free of charge');
do $$ begin
  perform pg_temp.call('undo', 'a');
  perform pg_temp.checked('items', 'c', '[{"key": "1", "name": "Mug", "unit": "piece"}, {"key": "2", "name": "Jar", "unit": "piece", "price": "2"}]');
  perform pg_temp.call('apply', 'c');
end $$;
select is(concat_ws(', ', pg_temp.item('Mug'), pg_temp.item('Jar')), '0 bought, 200 sold bought', 'brought again, the file that comes last says what is sold');

-- ── what a business buys already ────────────────────────────────────────────────────────────────────────────
insert into public.services (id, workspace_id, name, price_cents, stockable, purchasable, inventory_unit)
select pg_temp.u(500 + n * 10 + i), pg_temp.u(100 + n), 'Goods ' || i, 100, i <> 5, false, 'piece' from generate_series(1, 3) n, generate_series(1, 5) i;
insert into public.suppliers (id, workspace_id, name, supplier_number)
select pg_temp.u(600 + n), pg_temp.u(100 + n), 'Mill', 'F-' || n from generate_series(1, 2) n;
insert into public.purchase_orders (id, workspace_id, year, number, supplier_id, currency, created_by_member_id)
values (pg_temp.u(701), pg_temp.u(101), 2026, 1, pg_temp.u(601), 'EUR', pg_temp.u(201));
insert into public.purchase_order_lines (workspace_id, order_id, line_no, service_id, quantity, unit_price_cents) values
  (pg_temp.u(101), pg_temp.u(701), 1, pg_temp.u(511), 1, 100), (pg_temp.u(101), pg_temp.u(701), 2, pg_temp.u(515), 1, 100);
insert into public.purchase_documents (id, workspace_id, kind, currency, supplier_id, submitter_member_id, payer_kind)
values (pg_temp.u(711), pg_temp.u(102), 'bill', 'EUR', pg_temp.u(602), pg_temp.u(202), 'unpaid');
insert into public.purchase_lines (workspace_id, purchase_id, line_no, service_id, gross_cents) values (pg_temp.u(102), pg_temp.u(711), 1, pg_temp.u(522), 100);
insert into public.supplier_item_mappings (workspace_id, supplier_id, item_id, article_ref) values
  (pg_temp.u(102), pg_temp.u(602), pg_temp.u(523), 'M-3');
create function pg_temp.bought(p_ws int) returns text language sql volatile as $f$
  select coalesce(string_agg(name, ', ' order by name), 'none') from public.services
   where workspace_id = pg_temp.u(p_ws) and purchasable and name like 'Goods%' $f$;
-- BEGIN UPGRADE 1411_item_sold_and_bought.sql
do $step$
declare
  v_items int;
  v_businesses int;
begin
  with bought as (
    update public.services s set purchasable = true, stock_revision = s.stock_revision + 1
     where s.stockable and not s.purchasable
       and (exists (select 1 from public.purchase_order_lines l where l.service_id = s.id)
         or exists (select 1 from public.purchase_lines l where l.service_id = s.id)
         or exists (select 1 from public.supplier_item_mappings m where m.item_id = s.id and btrim(coalesce(m.article_ref, '')) <> ''))
    returning s.workspace_id)
  select count(*), count(distinct workspace_id) into v_items, v_businesses from bought;
  raise notice '1411: % items of % businesses are bought from now on, of % businesses in all',
    v_items, v_businesses, (select count(*) from public.workspaces);
end
$step$;
-- END UPGRADE
select is(pg_temp.bought(101), 'Goods 1', 'an item on a purchase order is bought, a service without stock is left alone');
select is(pg_temp.bought(102), 'Goods 2, Goods 3', 'so is one on a supplier''s bill and one with a supplier''s article number');
select is(pg_temp.bought(103), 'none', 'a business that bought nothing keeps what it has');
select is((select count(*) from public.services where workspace_id in (pg_temp.u(101), pg_temp.u(102), pg_temp.u(103)) and name like 'Goods%' and sellable and price_cents = 100),
  15::bigint, 'what is sold and at which price is not touched');

select * from finish();
rollback;
