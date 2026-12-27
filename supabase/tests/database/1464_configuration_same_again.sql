-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration that is brought in twice, by hand, empty or from the test side of a business: every arriving row has
-- its own local row, the preview says what the import does, and nothing is switched on, written or named that must not be.
begin;
select plan(32);

create or replace function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('deskilo.same.' || p)::uuid $$;
-- the caller from here on, without a change of the database role
create or replace function pg_temp.as_user(n int) returns void language plpgsql as $$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-00000000146' || n, 'role', 'authenticated')::text, true);
end $$;
create or replace function pg_temp.rows_of(p text, p_table text) returns jsonb language sql as $$ select public.configuration_rows_export(pg_temp.id(p), p_table) $$;
-- brings one table in and answers what was left out, as code:name
create or replace function pg_temp.bring(p text, p_table text, p_rows jsonb, p_mode text) returns text language sql as $$
  select coalesce(string_agg((e->>'code') || ':' || coalesce(e->>'name', ''), ',' order by ((e->>'code') || ':' || coalesce(e->>'name', '')) collate "C"), '')
    from jsonb_array_elements(public.configuration_rows_import(pg_temp.id(p), '{}', jsonb_build_object(p_table, p_rows), p_mode)) e $$;
-- what the preview of a deployment names for one entity, as op:key
create or replace function pg_temp.seen(p text, p_entity text, p_tables jsonb) returns text language sql as $$
  select coalesce(string_agg((i->>'op') || ':' || (i->>'key'), ',' order by ((i->>'op') || ':' || (i->>'key')) collate "C"), '')
    from jsonb_array_elements(public.configuration_change_set(pg_temp.id(p), jsonb_build_object('workspace', '{}'::jsonb, 'tables', p_tables), array[p_entity], 'mirror')->'entities') e,
         jsonb_array_elements(e->'items') i $$;
create or replace function pg_temp.offers(p text) returns text language sql as $$
  select coalesce(string_agg(name || ':' || price_cents || ':' || active, ',' order by name collate "C", price_cents), '') from public.services where workspace_id = pg_temp.id(p) $$;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00000000146' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'same-again-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(6, 7) n;
update public.profiles set display_name = 'Anna' where id = '00000000-0000-4000-8000-000000001467';
do $$
declare v_name text;
begin
  perform pg_temp.as_user(6);
  foreach v_name in array array['a', 'b', 'c', 'd'] loop
    perform set_config('deskilo.same.' || v_name, public.create_workspace('Same ' || v_name, 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, false);
  end loop;
  update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true, "sessions": true, "sessionPasses": true, "configurableSettings": true, "deployments": true}'
   where id in (pg_temp.id('a'), pg_temp.id('b'), pg_temp.id('c'), pg_temp.id('d'));
end $$;

-- ── two arriving rows of one name are two rows here ──
do $$ begin
  insert into public.services (workspace_id, name, price_cents) values (pg_temp.id('a'), 'Talk', 1000), (pg_temp.id('a'), 'Talk', 2000);
  insert into public.services (workspace_id, name, price_cents) values (pg_temp.id('b'), 'Talk', 500);
  perform pg_temp.bring('b', 'services', pg_temp.rows_of('a', 'services'), 'mirror');
end $$;
select is(pg_temp.offers('b'), 'Talk:1000:true,Talk:2000:true', 'two offers called alike arrive as two');
do $$ begin
  delete from public.services s using public.configuration_row_origins o
   where o.workspace_id = pg_temp.id('b') and o.row_id = s.id and o.row_key = pg_temp.rows_of('a', 'services')->0->>'row_key';
  perform pg_temp.bring('b', 'services', pg_temp.rows_of('a', 'services'), 'mirror');
end $$;
select is(pg_temp.offers('b'), 'Talk:1000:true,Talk:2000:true', 'a row that belongs to another arriving row is not taken by the first of the same name');
do $$
declare v_room jsonb := '{"name": "Nook", "kind": "hall", "capacity": 4}';
begin
  insert into public.session_rooms (workspace_id, name, capacity) values (pg_temp.id('a'), 'Cellar', 5), (pg_temp.id('b'), 'Attic', 3);
  perform pg_temp.bring('b', 'session_rooms', pg_temp.rows_of('a', 'session_rooms'), 'mirror');
  update public.session_rooms set name = 'Attic' where workspace_id = pg_temp.id('a');
  perform set_config('deskilo.same.rooms', jsonb_build_array(v_room || jsonb_build_object('row_key', 'r' || repeat('1', 32)), v_room || jsonb_build_object('row_key', 'r' || repeat('2', 32)))::text, false);
end $$;
select lives_ok($q$select pg_temp.bring('b', 'session_rooms', pg_temp.rows_of('a', 'session_rooms'), 'mirror')$q$, 'a room renamed to the name of another room of here does not stop a deployment');
select is((select string_agg(name, ',' order by name collate "C") from public.session_rooms where workspace_id = pg_temp.id('b')), 'Attic,Cellar', 'and both rooms keep their names');
select is(pg_temp.bring('b', 'session_rooms', current_setting('deskilo.same.rooms')::jsonb, 'mirror'), 'clash:Nook', 'where a name can only stand once, the second arriving row is named and stays out');

-- ── an empty list: the preview and the import say the same ──
do $$ begin
  insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (pg_temp.id('b'), 'crate', 'Crate', 'count', 6, 1);
  insert into public.service_categories (workspace_id, code, label) values (pg_temp.id('b'), 'drawing', 'Drawing');
  insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, price_minor, currency) values (pg_temp.id('b'), 'session_pass', 'Five', 5, 90, 5000, 'EUR');
end $$;
select is(pg_temp.seen('b', e.entity, jsonb_build_object(e.tab, '[]'::jsonb)), '', format('an empty list of %s removes nothing, and the preview names nothing', e.entity))
  from (values ('class_rooms', 'session_rooms'), ('activities', 'service_categories'), ('units', 'workspace_units')) e(entity, tab);
select is((select string_agg(pg_temp.seen('b', e, '{}'), '') from unnest(array['class_rooms', 'activities', 'units', 'services', 'passes', 'business_settings', 'business_kinds']) e), '',
  'a part the source does not carry is named by nobody');
select is(pg_temp.seen('b', 'passes', '{"session_entitlement_products": []}'), 'remove:Five', 'an empty list of passes closes the one of here, says the preview');
do $$ begin
  perform pg_temp.bring('b', 'session_entitlement_products', '[]', 'mirror');
  perform pg_temp.bring('b', 'session_rooms', '[]', 'mirror');
end $$;
select is((select bool_or(active) from public.session_entitlement_products where workspace_id = pg_temp.id('b') and legacy is null), false, 'and so does the import');
select is((select count(*)::int from public.session_rooms where workspace_id = pg_temp.id('b') and retired_at is null), 3, 'while the rooms stay');
select is(public.configuration_rows_fence('{"services": []}', 'services'), '{}'::jsonb, 'an empty list priced in another currency says nothing about the offers of here');

-- ── a row without its price ──
select is(pg_temp.bring('b', 'services', jsonb_build_array((pg_temp.rows_of('a', 'services')->0) - 'price_cents' || jsonb_build_object('name', x.name, 'row_key', x.key) || x.more), 'merge'),
  'price:' || x.name, format('%s: a row without a price is named', x.name))
  from (values ('By hand', 'r' || repeat('3', 32), '{}'::jsonb), ('No currency', 'r' || repeat('4', 32), '{"currency": null}'), ('Null price', 'r' || repeat('5', 32), '{"price_cents": null}')) x(name, key, more);
select is((select string_agg(name || ':' || price_cents || ':' || active, ',' order by name collate "C") from public.services where workspace_id = pg_temp.id('b') and name <> 'Talk'),
  'By hand:0:false,No currency:0:false,Null price:0:false', 'and waits switched off');

-- ── the kind of the business asks for the right of its setting ──
do $$
declare v_kinds text[] := array(select code from public.business_kinds where active order by sort_order limit 2);
begin
  perform public.store_setting(pg_temp.id('b'), 'business.kind', to_jsonb(v_kinds[1]), '', null);
  insert into public.members (workspace_id, user_id) values (pg_temp.id('a'), '00000000-0000-4000-8000-000000001467'), (pg_temp.id('b'), '00000000-0000-4000-8000-000000001467');
  perform pg_temp.as_user(7);
  perform set_config('deskilo.same.kind', public.configuration_settings_import(pg_temp.id('b'), jsonb_build_object('business_kind', v_kinds[2]), null, 'mirror')::text, false);
  perform pg_temp.as_user(6);
  perform set_config('deskilo.same.kept', (public.setting_value(pg_temp.id('b'), 'business.kind') = to_jsonb(v_kinds[1]))::text, false);
end $$;
select is(current_setting('deskilo.same.kept'), 'true', 'somebody without that right does not change what kind of business it is');
select is(current_setting('deskilo.same.kind')::jsonb->0->>'code', 'permission', 'and the answer names it');

-- ── a name is a word of its own ──
do $$ begin insert into public.session_practitioners (workspace_id, display_name) values (pg_temp.id('a'), 'Odile Vann'); end $$;
create or replace function pg_temp.save(p_name text, p_description text) returns uuid language sql as $$
  select public.save_workspace_as_template(pg_temp.id('a'), 'same', p_name, p_description, 'private') $$;
create or replace function pg_temp.says(p text) returns void language sql as $$
  update public.services set description = p where workspace_id = pg_temp.id('a') and price_cents = 1000 $$;
do $$ begin perform pg_temp.says('An evening in Savannah'); end $$;
select lives_ok($q$select pg_temp.save('A plain one', 'For Annabel lovers')$q$, 'a word that only holds a name is no name');
do $$ begin perform pg_temp.says('ask (Anna), she knows'); end $$;
select throws_ok($q$select pg_temp.save('A plain one', '')$q$, 'DKG11', null, 'the name of a member as a word is refused');
do $$ begin perform pg_temp.says('with odile vann'); end $$;
select throws_ok($q$select pg_temp.save('A plain one', '')$q$, 'DKG11', null, 'and so is the name of a teacher');
do $$ begin perform pg_temp.says(''); end $$;
select throws_ok($q$select pg_temp.save('Classes of Odile Vann', '')$q$, 'DKG11', null, 'in the name of the configuration');
select throws_ok($q$select pg_temp.save('A plain one', 'write to hello@example.org')$q$, 'DKG11', null, 'and an address in its description');

-- every text is read as it is written, also inside an object, a list and the name of a field
do $$ begin
  insert into public.session_practitioners (workspace_id, display_name) values (pg_temp.id('a'), 'J. (Jo) Berg'), (pg_temp.id('a'), 'Kim [K');
end $$;
create or replace function pg_temp.check_text(p_table text, p_field text, p_value jsonb) returns void language sql as $$
  select public.configuration_text_check(pg_temp.id('a'), jsonb_build_object('tables', jsonb_build_object(p_table, jsonb_build_array(jsonb_build_object(p_field, p_value))))) $$;
select throws_ok(format('select pg_temp.check_text(%L, %L, %L)', x.tab, x.field, x.val), 'DKG11', null, format('a name is found %s', x.says))
  from (values ('service_categories', 'words', '{"class": "Our evening\nAnna"}', 'after a line break in the words of an activity'),
               ('session_entitlement_products', 'covers', '{"notes": ["one", "two\nAnna"]}', 'after a line break in a list'),
               ('session_entitlement_products', 'covers', '["with Anna"]', 'in a list of its own'),
               ('service_categories', 'words', '{"\tAnna": "x"}', 'in the name of a field'),
               ('services', 'description', '"by J. (Jo) Berg."', 'with a dot and brackets in it'),
               ('services', 'description', '"ask Kim [K"', 'with an open bracket in it')) x(tab, field, val, says);
select lives_ok($q$select pg_temp.check_text('services', 'description', '"by JX Jo Berg"')$q$, 'a dot and a bracket of a name stand for themselves');
select lives_ok($q$select pg_temp.check_text('service_categories', 'rooms', '["r0123456789012345678901234567890a"]')$q$, 'the key of a row is no telephone number');

select * from finish();
rollback;
