-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Several items are put on sale at the till, or taken off it, in one command (1487): all of them or none, by the right that
-- changes an item, each at the revision the person saw; the same request sent again changes nothing twice. Rolled back.
begin;
select plan(24);

create function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-1487%s', lpad(n::text, 8, '0'))::uuid $f$;
-- What a person gets for a change of [p_items], each written as "item:revision:sold": the answer, or "ERR code detail".
create function pg_temp.put(p_user int, p_req int, p_items text[], p_ws int default 101) returns text language plpgsql as $f$
declare
  v text; d text;
  v_items jsonb := (select jsonb_agg(jsonb_build_object('item_id', pg_temp.u(split_part(i, ':', 1)::int), 'revision', split_part(i, ':', 2)::int,
                                                        'sellable', split_part(i, ':', 3)::boolean) order by n) from unnest(p_items) with ordinality t(i, n));
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', pg_temp.u(p_user), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    v := public.set_items_on_sale_v1(pg_temp.u(p_ws), pg_temp.u(p_req), coalesce(v_items, '[]'::jsonb))::text;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := concat_ws(' ', 'ERR ' || sqlstate, nullif(d, ''));
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
-- What is on sale in a business, with the revision of every item.
create function pg_temp.sold(p_ws int default 101) returns text language sql volatile as $f$
  select string_agg(name || ' ' || (stock_revision - 1) || case when sellable then ' sold' else '' end, ', ' order by name collate "C")
    from public.services where workspace_id = pg_temp.u(p_ws) and stockable $f$;
-- The requests a business has on record.
create function pg_temp.requests() returns text language sql volatile as $f$
  select string_agg(operation || ' ' || n, ', ' order by operation) from (select operation, count(*) n from public.purchase_requests
    where workspace_id = pg_temp.u(101) group by operation) x $f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'on-sale-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions)
select pg_temp.u(100 + n), 'On sale ' || n, 'FR', 'EUR', 'Europe/Paris', pg_temp.u(n), '{"stockManagement": true, "services": true}', '{}' from generate_series(1, 2) n;
-- 1 and 2 own a business each; 3 is a member of the first without the right to change items
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(102), pg_temp.u(2), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, false, 'active');
insert into public.services (id, workspace_id, name, price_cents, active, sellable, stockable, stock_revision) values
  (pg_temp.u(11), pg_temp.u(101), 'Beer', 350, true, false, true, 1),
  (pg_temp.u(12), pg_temp.u(101), 'Coffee', 200, true, true, true, 1),
  (pg_temp.u(13), pg_temp.u(101), 'Leaflet', 0, true, false, true, 1),
  (pg_temp.u(14), pg_temp.u(101), 'Water', 0, true, true, true, 1),
  (pg_temp.u(21), pg_temp.u(102), 'Tea', 300, true, false, true, 1);

-- ── refused: nothing changes ───────────────────────────────────────────────────────────────────────────────
select is(pg_temp.put(1, 301, array['11:1:true', '12:9:false']), 'ERR DKG10', 'one item that changed since it was read refuses all');
select is(pg_temp.put(3, 302, array['11:1:true']), 'ERR DKN01', 'who may not change items is refused');
select is(pg_temp.put(2, 303, array['11:1:true']), 'ERR DKN01', 'so is somebody of another business');
select is(pg_temp.put(1, 304, array['11:1:true', '21:1:true']), 'ERR DKG04', 'an item of another business refuses all');
select is(pg_temp.put(1, 305, array['11:1:true', '13:1:true']),
  format('ERR DKG33 {"field": "price_cents", "reason": "price_missing", "item_id": "%s", "item_name": "Leaflet"}', pg_temp.u(13)),
  'an item without a price is asked for it, and refuses all');
select is(pg_temp.put(1, 306, array[]::text[]), 'ERR DKG11 {"field": "request", "reason": "malformed"}', 'a change of nothing is no request');
select is(pg_temp.put(1, 307, array['11:1:true', '11:1:false']), 'ERR DKG11 {"field": "request", "reason": "malformed"}', 'an item is named once');
select is(pg_temp.sold(), 'Beer 0, Coffee 0 sold, Leaflet 0, Water 0 sold', 'and not one item is changed by any of them');
select is(pg_temp.requests(), null, 'nor is a request on record');
select is(pg_temp.sold(102), 'Tea 0', 'nor the other business');

-- ── saved ──────────────────────────────────────────────────────────────────────────────────────────────────
select is((pg_temp.put(1, 310, array['12:1:false', '11:1:true'])::jsonb), jsonb_build_object('replayed', false, 'items', jsonb_build_array(
  jsonb_build_object('item_id', pg_temp.u(11), 'revision', 2), jsonb_build_object('item_id', pg_temp.u(12), 'revision', 2))), 'both changes are saved, each with its new revision');
select is(pg_temp.sold(), 'Beer 1 sold, Coffee 1, Leaflet 0, Water 0 sold', 'one is on sale, one is off it, the others stay');
select is(pg_temp.requests(), 'stock_item_save 2, stock_items_on_sale 1', 'each item leaves the record a saved item leaves');
select is((select string_agg(name || ' ' || price_cents, ', ' order by name) from public.services where id in (pg_temp.u(11), pg_temp.u(12))), 'Beer 350, Coffee 200',
  'the prices stay');

-- ── the same request again ─────────────────────────────────────────────────────────────────────────────────
select is((pg_temp.put(1, 310, array['12:1:false', '11:1:true'])::jsonb ->> 'replayed'), 'true', 'the same request sent again answers what it did');
select is(pg_temp.sold(), 'Beer 1 sold, Coffee 1, Leaflet 0, Water 0 sold', 'and does nothing twice');
select is(pg_temp.requests(), 'stock_item_save 2, stock_items_on_sale 1', 'nor is it on record twice');
select is(pg_temp.put(1, 310, array['12:2:true']), 'ERR DKG07', 'its id is not taken for another change');

-- ── free of charge ─────────────────────────────────────────────────────────────────────────────────────────
select is(pg_temp.put(1, 311, array['14:1:false']) like '%"replayed": false%', true, 'an item sold free of charge can be taken off sale');
select is(pg_temp.put(1, 312, array['14:2:true']),
  format('ERR DKG33 {"field": "price_cents", "reason": "price_missing", "item_id": "%s", "item_name": "Water"}', pg_temp.u(14)), 'then it has no price any more');

-- ── who may call it, and when ──────────────────────────────────────────────────────────────────────────────
select ok(not has_function_privilege('anon', 'public.set_items_on_sale_v1(uuid, uuid, jsonb)', 'execute'), 'nobody without an account may call it');
select ok(has_function_privilege('authenticated', 'public.set_items_on_sale_v1(uuid, uuid, jsonb)', 'execute'), 'a person signed in may');
update public.workspaces set feature_flags = '{"stockManagement": false, "services": true}' where id = pg_temp.u(101);
select is(pg_temp.put(1, 313, array['12:2:true']), 'ERR DKG01', 'a business that keeps no stock has no such change');
select is(pg_temp.sold(), 'Beer 1 sold, Coffee 1, Leaflet 0, Water 1', 'and its items stay');

select * from finish();
rollback;
