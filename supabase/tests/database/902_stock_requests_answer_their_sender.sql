-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4454: a request id is answered only to its sender, in the stock commands too. For each stock save, the home place
-- and the generic move: the sender sending the same request again gets the kept answer, another member sending the
-- same request id is refused (DKG31) and gets no answer, and the same id with other values is refused (DKG07). The
-- outcome of an earlier transfer is read again by its sender only. Rolled back.
begin;
select plan(36);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
-- the answer of a statement run as a signed-in user, or ERR, its code and its detail
create or replace function pg_temp.run_as(p_user int, p_sql text)
returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || d, '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return coalesce(v, 'null');
end
$f$;
create or replace function pg_temp.loc(p_code text) returns uuid language sql stable as $f$
  select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = p_code
$f$;
create or replace function pg_temp.rev(p_item int) returns int language sql stable as $f$
  select stock_revision from public.services where id = pg_temp.u(p_item)
$f$;
-- a save of the form (business, id, revision, request, body)
create or replace function pg_temp.save(p_user int, p_fn text, p_id uuid, p_rev int, p_req int, p_body text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.%s(%L, %L, %L, %L, %L::jsonb)::text', p_fn, pg_temp.u(101), p_id, p_rev, pg_temp.u(p_req), p_body))
$f$;
create or replace function pg_temp.sethome(p_user int, p_place uuid, p_req int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.set_stock_home_v1(%L, %L, null, %L, %L)::text', pg_temp.u(101), pg_temp.u(301), p_place, pg_temp.u(p_req)))
$f$;
create or replace function pg_temp.move(p_user int, p_req int, p_qty text) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select public.stock_move_v1(%L, %L, %L::jsonb, ''receipt'')::text', pg_temp.u(101), pg_temp.u(p_req),
    jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(303), 'quantity', p_qty, 'from', pg_temp.loc('SUPPLIER'), 'to', pg_temp.loc('MAIN')))))
$f$;
create or replace function pg_temp.outcome(p_user int, p_req int) returns text language sql as $f$
  select pg_temp.run_as(p_user, format('select (public.stock_command_outcome_v1(%L, %L) ->> ''operation'')', pg_temp.u(101), pg_temp.u(p_req)))
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'sender-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Senders', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockTakeOut": true, "stockReorder": true}', '{"member": ["viewStock", "manageStock"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, stock, inventory_unit, tracking, stockable) values
  (pg_temp.u(301), pg_temp.u(101), 'Beans', 900, true, null, 'piece', 'none', true),
  (pg_temp.u(302), pg_temp.u(101), 'Shirt', 2500, true, null, 'piece', 'none', true),
  (pg_temp.u(303), pg_temp.u(101), 'Water', 100, true, null, 'piece', 'none', true);
insert into public.suppliers (id, workspace_id, supplier_number, name) values (pg_temp.u(401), pg_temp.u(101), 'S-1', 'Beans Co');
do $d$ begin
  perform set_config('t.r301', pg_temp.rev(301)::text, false);
  perform set_config('t.r302', pg_temp.rev(302)::text, false);
end $d$;

-- ── the item ──
select is(pg_temp.save(1, 'save_stock_item_v1', pg_temp.u(301), current_setting('t.r301')::int, 701, '{"shelf_life_days": 30}')::jsonb ->> 'replayed', 'false',
  'the owner saves the item');
select is(pg_temp.save(2, 'save_stock_item_v1', pg_temp.u(301), current_setting('t.r301')::int, 701, '{"shelf_life_days": 30}'),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_stock_item_v1', pg_temp.u(301), current_setting('t.r301')::int, 701, '{"shelf_life_days": 30}')::jsonb ->> 'replayed', 'true',
  'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_stock_item_v1', pg_temp.u(301), current_setting('t.r301')::int, 701, '{"shelf_life_days": 31}'), 9), 'ERR DKG07',
  'the same request id with other values is refused');

-- ── a place ──
select set_config('t.place', pg_temp.save(1, 'save_stock_location_v1', null, null, 711,
  format('{"kind": "zone", "code": "Z1", "parent_id": "%s"}', pg_temp.loc('MAIN'))), false);
select is(current_setting('t.place')::jsonb ->> 'replayed', 'false', 'the owner makes a place');
select is(pg_temp.save(2, 'save_stock_location_v1', null, null, 711, format('{"kind": "zone", "code": "Z1", "parent_id": "%s"}', pg_temp.loc('MAIN'))),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_stock_location_v1', null, null, 711, format('{"kind": "zone", "code": "Z1", "parent_id": "%s"}', pg_temp.loc('MAIN'))),
  (current_setting('t.place')::jsonb || '{"replayed": true}')::text, 'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_stock_location_v1', null, null, 711, format('{"kind": "zone", "code": "Z2", "parent_id": "%s"}', pg_temp.loc('MAIN'))), 9),
  'ERR DKG07', 'the same request id with other values is refused');

-- ── a dimension ──
select is(pg_temp.save(1, 'save_item_dimension_v1', null, null, 721, '{"name": "Colour", "values": [{"label": "Red"}, {"label": "Blue"}]}')::jsonb ->> 'replayed',
  'false', 'the owner makes a dimension');
select is(pg_temp.save(2, 'save_item_dimension_v1', null, null, 721, '{"name": "Colour", "values": [{"label": "Red"}, {"label": "Blue"}]}'),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_item_dimension_v1', null, null, 721, '{"name": "Colour", "values": [{"label": "Red"}, {"label": "Blue"}]}')::jsonb ->> 'replayed',
  'true', 'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_item_dimension_v1', null, null, 721, '{"name": "Colour"}'), 9), 'ERR DKG07', 'the same request id with other values is refused');
do $d$ begin
  perform set_config('t.colour', (select id::text from public.item_dimensions where workspace_id = pg_temp.u(101) and name = 'Colour'), false);
  perform set_config('t.red', (select id::text from public.item_dimension_values where label = 'Red' and dimension_id = current_setting('t.colour')::uuid), false);
end $d$;

-- ── the variants of an item ──
select is(pg_temp.save(1, 'save_item_variants_v1', pg_temp.u(302), current_setting('t.r302')::int, 731,
    format('[{"values": {"%s": "%s"}}]', current_setting('t.colour'), current_setting('t.red')))::jsonb ->> 'replayed', 'false',
  'the owner saves the shirt''s variants');
select is(pg_temp.save(2, 'save_item_variants_v1', pg_temp.u(302), current_setting('t.r302')::int, 731,
    format('[{"values": {"%s": "%s"}}]', current_setting('t.colour'), current_setting('t.red'))),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_item_variants_v1', pg_temp.u(302), current_setting('t.r302')::int, 731,
    format('[{"values": {"%s": "%s"}}]', current_setting('t.colour'), current_setting('t.red')))::jsonb ->> 'replayed', 'true',
  'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_item_variants_v1', pg_temp.u(302), current_setting('t.r302')::int, 731, '[]'), 9), 'ERR DKG07',
  'the same request id with other values is refused');

-- ── a supplier's article ──
select is(pg_temp.save(1, 'save_supplier_item_mapping_v1', null, null, 741,
    format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "B-1"}', pg_temp.u(401), pg_temp.u(301)))::jsonb ->> 'replayed', 'false',
  'the owner names the supplier''s article');
select is(pg_temp.save(2, 'save_supplier_item_mapping_v1', null, null, 741,
    format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "B-1"}', pg_temp.u(401), pg_temp.u(301))),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_supplier_item_mapping_v1', null, null, 741,
    format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "B-1"}', pg_temp.u(401), pg_temp.u(301)))::jsonb ->> 'replayed', 'true',
  'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_supplier_item_mapping_v1', null, null, 741,
    format('{"supplier_id": "%s", "item_id": "%s", "article_ref": "B-2"}', pg_temp.u(401), pg_temp.u(301))), 9), 'ERR DKG07',
  'the same request id with other values is refused');

-- ── a reorder point ──
select is(pg_temp.save(1, 'save_stock_reorder_point_v1', null, null, 751,
    format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(301), pg_temp.loc('MAIN')))::jsonb ->> 'replayed', 'false',
  'the owner sets a reorder point');
select is(pg_temp.save(2, 'save_stock_reorder_point_v1', null, null, 751,
    format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(301), pg_temp.loc('MAIN'))),
  'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.save(1, 'save_stock_reorder_point_v1', null, null, 751,
    format('{"item_id": "%s", "site_id": "%s", "reorder_point": "5"}', pg_temp.u(301), pg_temp.loc('MAIN')))::jsonb ->> 'replayed', 'true',
  'the owner sending it again gets the kept answer');
select is(left(pg_temp.save(1, 'save_stock_reorder_point_v1', null, null, 751,
    format('{"item_id": "%s", "site_id": "%s", "reorder_point": "6"}', pg_temp.u(301), pg_temp.loc('MAIN'))), 9), 'ERR DKG07',
  'the same request id with other values is refused');

-- ── the home place ──
select is(pg_temp.sethome(1, pg_temp.loc('MAIN'), 761)::jsonb ->> 'replayed', 'false', 'the owner sets the item''s home place');
select is(pg_temp.sethome(2, pg_temp.loc('MAIN'), 761), 'ERR DKG31 {"reason": "request_owner"}',
  'another member sending the same request id is refused and gets no answer');
select is(pg_temp.sethome(1, pg_temp.loc('MAIN'), 761)::jsonb ->> 'replayed', 'true', 'the owner sending it again gets the kept answer');
select is(left(pg_temp.sethome(1, pg_temp.loc('Z1'), 761), 9), 'ERR DKG07', 'the same request id with other values is refused');

-- ── the generic move ──
select set_config('t.move', pg_temp.move(1, 771, '10'), false);
select is(current_setting('t.move')::jsonb ->> 'request_id', pg_temp.u(771)::text, 'the owner receives ten pieces');
select is(pg_temp.move(2, 771, '10'), 'ERR DKG31 {"reason": "request_owner"}', 'another member sending the same request id is refused and gets no answer');
select is(pg_temp.move(1, 771, '10'), current_setting('t.move'), 'the owner sending it again gets the kept answer');
select is(left(pg_temp.move(1, 771, '11'), 9), 'ERR DKG07', 'the same request id with other values is refused');
select is((select sum(quantity) from public.stock_balances where item_id = pg_temp.u(303) and location_id = pg_temp.loc('MAIN'))::text, '10.000000',
  'and the goods were received once');

-- ── the outcome of a transfer, read again ──
select pg_temp.run_as(1, format('select public.stock_transfer_v1(%L, %L, %L::jsonb)::text', pg_temp.u(101), pg_temp.u(781),
  jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(303), 'quantity', '1', 'from', pg_temp.loc('MAIN'), 'to', pg_temp.loc('Z1')))));
select is(pg_temp.outcome(1, 781), 'stock_transfer', 'the sender reads the outcome of the transfer again');
select is(pg_temp.outcome(2, 781), 'ERR DKG31 {"reason": "request_owner"}', 'another member reading it is refused and is told nothing of it');
select is(pg_temp.outcome(2, 799), 'null', 'an unknown request has no outcome');

select * from finish();
rollback;
