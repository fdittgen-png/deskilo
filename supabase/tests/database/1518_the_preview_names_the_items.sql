-- SPDX-License-Identifier: AGPL-3.0-or-later
-- The preview of a changed group names each item with its old and its new value, and saving does the same: a value
-- written into the item, a live value, one the item keeps, one goods that moved hold fast, a sub-group, and a group moved
-- under another parent. The move of one item answers the same way. Who may not see the finances reads no price and no
-- VAT rate; an id is answered as a name; two hundred lines are named, those that cannot change first. Rolled back.
begin;
select plan(17);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text, p_delegated boolean default false)
returns text language plpgsql as $f$
declare v text;
begin
  perform set_config('request.jwt.claims',
    case when p_user is null then '' else
    (jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')
     || case when p_delegated then '{"client_id": "assistant"}'::jsonb else '{}'::jsonb end)::text end, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    v := 'ERR ' || sqlstate;
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
-- save a group: user, request, group, expected revision, body, apply
create or replace function pg_temp.sv(p_user int, p_req int, p_group int, p_exp int, p_body text, p_apply boolean default true, p_ws int default 101, p_delegated boolean default false) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.item_group_save_v1(%L, %L, %L, %s, %L::jsonb, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_group), p_exp, p_body, p_apply), p_delegated)
$f$;
create or replace function pg_temp.asg(p_user int, p_req int, p_item int, p_exp int, p_group int, p_apply boolean default true, p_ws int default 101) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.item_group_assign_v1(%L, %L, %L, %s, %L, %L)::text',
    pg_temp.u(p_ws), pg_temp.u(p_req), pg_temp.u(p_item), p_exp, case when p_group is null then null else pg_temp.u(p_group)::text end, p_apply))
$f$;

create or replace function pg_temp.rev(p_item int) returns int language sql stable as $f$
  select stock_revision from public.services where id = pg_temp.u(p_item)
$f$;
-- the lines of a preview as one text: item, parameter, what, old, new, reason; by name and parameter
create or replace function pg_temp.lines(p text) returns text language sql immutable as $f$
  select string_agg(concat_ws(' ', r ->> 'item', r ->> 'parameter', r ->> 'what', coalesce(r ->> 'old', '-') || '>' || coalesce(r ->> 'new', '-'), r ->> 'reason'),
                    '; ' order by r ->> 'item' collate "C", r ->> 'parameter' collate "C")
    from jsonb_array_elements(p::jsonb -> 'rows') r
$f$;
-- what the server holds in force for the items and parameters the preview named, in the form of the lines
create or replace function pg_temp.now_in_force(p text) returns text language sql stable as $f$
  select string_agg(concat_ws(' ', r ->> 'item', r ->> 'parameter',
      coalesce(public.item_effective_core((r ->> 'item_id')::uuid) #>> array['parameters', r ->> 'parameter', 'value'], '-')),
      '; ' order by r ->> 'item' collate "C", r ->> 'parameter' collate "C")
    from jsonb_array_elements(p::jsonb -> 'rows') r
$f$;
-- what the preview promised of them: the new value where it changes, the old one where it stays
create or replace function pg_temp.promised(p text) returns text language sql immutable as $f$
  select string_agg(concat_ws(' ', r ->> 'item', r ->> 'parameter', coalesce(case r ->> 'what' when 'changes' then r ->> 'new' else r ->> 'old' end, '-')),
      '; ' order by r ->> 'item' collate "C", r ->> 'parameter' collate "C")
    from jsonb_array_elements(p::jsonb -> 'rows') r
$f$;
create temp table said (k text primary key, v text) on commit drop;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'prv-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(1, 3) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, feature_flags, role_permissions) values
  (pg_temp.u(101), 'Preview', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1),
   '{"services": true, "stockManagement": true, "stockItemGroups": true}', '{"member": ["viewStock"], "admin": ["manageStock"]}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(203), pg_temp.u(101), pg_temp.u(3), false, true, 'active');
insert into public.vat_rates (id, workspace_id, label, percent, is_default) values
  (pg_temp.u(401), pg_temp.u(101), 'Standard', 20, true), (pg_temp.u(402), pg_temp.u(101), 'Reduced', 5.5, false);
insert into public.item_groups (id, workspace_id, parent_id, name, revision, tracking, shelf_life_days, min_age, default_sale_price_cents) values
  (pg_temp.u(501), pg_temp.u(101), null, 'Dairy', 1, 'none', 7, 12, 200),
  (pg_temp.u(502), pg_temp.u(101), pg_temp.u(501), 'Cheese', 1, null, null, null, null),
  (pg_temp.u(503), pg_temp.u(101), null, 'Cellar', 1, 'none', 90, 18, 500);
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, group_id, shelf_life_days, group_overrides, min_age) values
  (pg_temp.u(301), pg_temp.u(101), 'Milk', 150, true, 'piece', 'none', true, pg_temp.u(501), 7, '{}', null),
  (pg_temp.u(302), pg_temp.u(101), 'Yogurt', 120, true, 'piece', 'none', true, pg_temp.u(501), 3, '{shelf_life_days}', 6),
  (pg_temp.u(303), pg_temp.u(101), 'Gouda', 900, true, 'piece', 'none', true, pg_temp.u(502), 7, '{}', null),
  (pg_temp.u(305), pg_temp.u(101), 'Cream', 200, true, 'piece', 'none', true, pg_temp.u(501), 7, '{}', null);
select pg_temp.run_as(pg_temp.u(1), format('select public.stock_move_v1(%L, %L, %L::jsonb, %L)::text', pg_temp.u(101), pg_temp.u(900),
  format('[{"item_id": "%s", "quantity": "5", "from": "%s", "to": "%s"}]', pg_temp.u(305),
    (select id from public.stock_locations where workspace_id = pg_temp.u(101) and kind = 'supplier' limit 1),
    (select id from public.stock_locations where workspace_id = pg_temp.u(101) and code = 'MAIN')), 'receipt'));

-- ── a changed group ──
insert into said values ('body', '{"parameters": {"tracking": "lot", "shelf_life_days": 10, "min_age": 16}}');
insert into said select 'dry', pg_temp.sv(1, 0, 501, 1, (select v from said where k = 'body'), false);
select is(pg_temp.lines((select v from said where k = 'dry')),
  'Cream min_age changes 12>16; Cream shelf_life_days changes 7>10; Cream tracking cannot none>lot has_movements; '
  'Gouda min_age changes 12>16; Gouda shelf_life_days changes 7>10; Gouda tracking changes none>lot; '
  'Milk min_age changes 12>16; Milk shelf_life_days changes 7>10; Milk tracking changes none>lot; '
  'Yogurt min_age keeps_own 6>16; Yogurt shelf_life_days keeps_own 3>10; Yogurt tracking changes none>lot',
  'the preview names each item with its old and its new value');
select is((select v from said where k = 'dry')::jsonb -> 'rows' -> 0 ->> 'what', 'cannot', 'what cannot change stands first');
select is((select v from said where k = 'dry')::jsonb -> 'rows' -> 11 ->> 'what', 'keeps_own', 'what keeps its own stands last');
select is((select v from said where k = 'dry')::jsonb ->> 'rows_left', '0', 'nothing is left unnamed');
select is((select v from said where k = 'dry')::jsonb -> 'skipped', jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(305), 'item', 'Cream',
  'parameter', 'tracking', 'reason', 'has_movements')), 'the older list names its item beside the id');
insert into said select 'saved', pg_temp.sv(1, 910, 501, 1, (select v from said where k = 'body'));
select is((select v::jsonb - array['applied', 'rows', 'rows_left', 'skipped'] from said where k = 'dry'),
  (select v::jsonb - array['applied', 'rows', 'rows_left', 'skipped'] from said where k = 'saved'), 'saving counts as the preview did');
select is(pg_temp.now_in_force((select v from said where k = 'dry')), pg_temp.promised((select v from said where k = 'dry')), 'and saving does the same');
select is((select (v::jsonb ? 'rows') || ' ' || (v::jsonb ->> 'skipped') from said where k = 'saved'),
  'false ' || jsonb_build_array(jsonb_build_object('item_id', pg_temp.u(305), 'parameter', 'tracking', 'reason', 'has_movements'))::text,
  'the answer kept for a repeated request does not grow');

-- ── a group moved under another parent ──
insert into said values ('move', format('{"parent_id": "%s"}', pg_temp.u(503)));
insert into said select 'move_dry', pg_temp.sv(1, 0, 502, 1, (select v from said where k = 'move'), false);
select is(pg_temp.lines((select v from said where k = 'move_dry')),
  'Gouda default_sale_price_cents changes 200>500; Gouda min_age changes 16>18; Gouda shelf_life_days changes 10>90; Gouda tracking changes lot>none',
  'a group under another parent says what its items change to');
select is(pg_temp.lines(pg_temp.sv(3, 0, 502, 1, (select v from said where k = 'move'), false)),
  'Gouda default_sale_price_cents changes ->-; Gouda min_age changes 16>18; Gouda shelf_life_days changes 10>90; Gouda tracking changes lot>none',
  'without the finances a price is named without its value');
select is((select string_agg(r ->> 'parameter', ',') from jsonb_array_elements(pg_temp.sv(3, 0, 502, 1, (select v from said where k = 'move'), false)::jsonb -> 'rows') r
            where r ->> 'hidden' = 'true'), 'default_sale_price_cents', 'and the line says that it is kept back');
insert into said select 'moved', pg_temp.sv(1, 911, 502, 1, (select v from said where k = 'move'));
select is(pg_temp.now_in_force((select v from said where k = 'move_dry')), pg_temp.promised((select v from said where k = 'move_dry')), 'saving that move does the same');

-- ── one item into another group ──
insert into said select 'asg_dry', pg_temp.asg(1, 0, 302, pg_temp.rev(302), 503, false);
select is(pg_temp.lines((select v from said where k = 'asg_dry')),
  'Yogurt default_sale_price_cents changes 200>500; Yogurt min_age keeps_own 6>18; Yogurt shelf_life_days keeps_own 3>90; Yogurt tracking changes lot>none',
  'the move of an item answers the same way');
insert into said select 'asg', pg_temp.asg(1, 912, 302, pg_temp.rev(302), 503);
select is(pg_temp.now_in_force((select v from said where k = 'asg_dry')), pg_temp.promised((select v from said where k = 'asg_dry')), 'and moving it does the same');

-- ── an id is a name, a factor one number, a long list is cut ──
select is(pg_temp.lines(pg_temp.sv(1, 0, 503, 1, format('{"parameters": {"vat_rate_id": "%s"}}', pg_temp.u(402)), false)),
  'Gouda vat_rate_id changes ->{"name": "Reduced", "percent": 5.5}; Yogurt vat_rate_id changes ->{"name": "Reduced", "percent": 5.5}', 'a VAT rate is named, never answered as an id');
select is(pg_temp.lines(pg_temp.sv(1, 0, 503, 1, '{"parameters": {"default_purchase_unit": "kg", "default_purchase_factor_num": 1, "default_purchase_factor_den": 3}}', false)),
  'Gouda default_purchase_factor_den changes ->1/3; Gouda default_purchase_factor_num changes ->1/3; Gouda default_purchase_unit changes ->{"code": "kg", "name": null}; '
  'Yogurt default_purchase_factor_den changes ->1/3; Yogurt default_purchase_factor_num changes ->1/3; Yogurt default_purchase_unit changes ->{"code": "kg", "name": null}', 'a factor is answered as one number');
insert into public.services (id, workspace_id, name, price_cents, active, inventory_unit, tracking, stockable, group_id)
select pg_temp.u(1000 + n), pg_temp.u(101), 'Wine ' || n, 100, true, 'piece', 'none', true, pg_temp.u(503) from generate_series(1, 250) n;
select is((select jsonb_array_length(a -> 'rows') || ' ' || (a ->> 'rows_left') || ' ' || (a #>> '{parameters,min_age,affected}')
             from (select pg_temp.sv(1, 0, 503, 1, '{"parameters": {"min_age": 21}}', false)::jsonb a) x),
  '200 52 251', 'two hundred lines are named, the rest is counted');
select * from finish();
rollback;
