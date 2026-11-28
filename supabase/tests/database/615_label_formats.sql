-- SPDX-License-Identifier: AGPL-3.0-or-later
-- #4523 (1008): label formats are governed ids. An item or a group names one of the server's formats or none; any
-- other is refused (DKL02 label_format). The label read gives, for who may read the stock where labels are on, the
-- format in force (the item's own, else its group's), the text a cleared format held, the price of the unit the item
-- sells by and its codes, GTIN first. Choosing a format clears the mark. Rolled back.
begin;
select plan(12);

create or replace function pg_temp.u(n int) returns uuid language sql immutable as $f$
  select format('00000000-0000-4000-8000-%s', lpad(n::text, 12, '0'))::uuid
$f$;
create or replace function pg_temp.run_as(p_user uuid, p_sql text) returns text language plpgsql as $f$
declare v text; d text;
begin
  perform set_config('request.jwt.claims', jsonb_build_object('sub', p_user, 'role', 'authenticated', 'aal', 'aal2')::text, true);
  set local role authenticated;
  begin
    execute p_sql into v;
  exception when others then
    get stacked diagnostics d = pg_exception_detail;
    v := 'ERR ' || sqlstate || coalesce(' ' || nullif(d, ''), '');
  end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end
$f$;
create or replace function pg_temp.sqlstate_of(p_sql text) returns text language plpgsql as $f$
begin execute p_sql; return 'none'; exception when others then return sqlstate; end
$f$;
-- the labels of the two items, read as [p_user]
create or replace function pg_temp.read(p_user int) returns text language sql as $f$
  select pg_temp.run_as(pg_temp.u(p_user), format('select public.stock_label_items_v1(%L, array[%L, %L]::uuid[])::text',
    pg_temp.u(101), pg_temp.u(301), pg_temp.u(302)))
$f$;
create or replace function pg_temp.of(p_read text, p_item int, p_key text) returns text language sql as $f$
  select e ->> p_key from jsonb_array_elements(case when p_read like '[%' then p_read::jsonb else '[]'::jsonb end) e
   where e ->> 'item_id' = pg_temp.u(p_item)::text
$f$;
grant execute on all functions in schema pg_temp to authenticated, anon;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(n), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'tlabel-' || n || '@deskilo.test', '', now(), now(), now()
  from generate_series(1, 2) n;
insert into public.workspaces (id, name, country_code, currency_code, timezone, created_by, vat_regime, feature_flags) values
  (pg_temp.u(101), 'Labels', 'FR', 'EUR', 'Europe/Paris', pg_temp.u(1), 'vat_registered',
   '{"services": true, "stockManagement": true, "stockItemGroups": true, "stockLabels": true}');
insert into public.members (id, workspace_id, user_id, is_owner, is_admin, status) values
  (pg_temp.u(201), pg_temp.u(101), pg_temp.u(1), true, true, 'active'),
  (pg_temp.u(202), pg_temp.u(101), pg_temp.u(2), false, false, 'active');
insert into public.item_groups (id, workspace_id, name, label_template) values
  (pg_temp.u(401), pg_temp.u(101), 'Drinks', 'tag_58');
insert into public.services (id, workspace_id, name, price_cents, stockable, sellable, inventory_unit, group_id) values
  (pg_temp.u(301), pg_temp.u(101), 'Oat milk', 249, true, true, 'l', pg_temp.u(401)),
  (pg_temp.u(302), pg_temp.u(101), 'Syrup', 650, true, true, 'l', pg_temp.u(401));
insert into public.item_codes (workspace_id, item_id, code, kind) values
  (pg_temp.u(101), pg_temp.u(301), 'MILK-1', 'own'),
  (pg_temp.u(101), pg_temp.u(301), '4006381333931', 'gtin');

select is((select string_agg(key, ',' order by sort_order) from public.label_formats), 'shelf_a4_2x7,shelf_a4_3x8,tag_58,tag_80',
  'the server keeps the four formats the app prints');
select is(pg_temp.sqlstate_of(format('update public.services set label_template = %L where id = %L', 'A4 big', pg_temp.u(301))), 'DKL02',
  'a format the server does not know is refused');
select is(pg_temp.sqlstate_of(format('update public.item_groups set label_template = %L where id = %L', 'shelf-small', pg_temp.u(401))), 'DKL02',
  'a group cannot name an unknown format either');

update public.services set label_template = 'shelf_a4_2x7' where id = pg_temp.u(302);
select is(pg_temp.of(pg_temp.read(1), 301, 'format'), 'tag_58', 'an item without its own format prints in its group''s');
select is(pg_temp.of(pg_temp.read(1), 302, 'format'), 'shelf_a4_2x7', 'an item''s own format overrides its group''s');
select is(pg_temp.of(pg_temp.read(1), 301, 'price_minor'), '249', 'the price is the item''s gross price of the unit it sells by');
select is((pg_temp.of(pg_temp.read(1), 301, 'codes'))::jsonb -> 0 ->> 'kind', 'gtin', 'the GTIN comes first among the codes');

update public.item_groups set label_template = null, label_template_lost = 'A4 big' where id = pg_temp.u(401);
select is(pg_temp.of(pg_temp.read(1), 301, 'format_lost'), 'A4 big', 'an item inheriting a cleared format is marked with the text it held');
update public.item_groups set label_template = 'tag_80' where id = pg_temp.u(401);
select is((select label_template_lost from public.item_groups where id = pg_temp.u(401)), null, 'choosing a format again clears the mark');

select ok(pg_temp.read(2) like 'ERR %', 'who may not read the stock reads no labels');
update public.workspaces set feature_flags = feature_flags || '{"stockLabels": false}' where id = pg_temp.u(101);
select ok(pg_temp.read(1) like 'ERR %', 'with labels off nothing is read');
select is((select label_template from public.services where id = pg_temp.u(302)), 'shelf_a4_2x7', 'with labels off a stored format is kept');

select * from finish();
rollback;
