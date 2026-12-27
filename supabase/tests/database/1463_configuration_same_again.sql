-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration that is brought in twice, by hand, empty or from the test side of a business: every arriving row has
-- its own local row, the preview says what the import does, and nothing is switched on, written or named that must not be.
begin;
select plan(58);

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

-- ── the answers of the setup ──
create or replace function pg_temp.journey(p text) returns text language sql as $$
  select (answers || levels)::text || ' ' || (answer_sources || level_sources)::text from public.workspace_setup_journeys where workspace_id = pg_temp.id(p) $$;
create or replace function pg_temp.setup_of(p text) returns jsonb language sql as $$ select public.export_workspace_configuration(pg_temp.id(p))->'tables'->'workspace_setup_journeys' $$;
do $$ begin
  perform public.setup_journey_store(pg_temp.id('a'), '{"sells": true, "guessed": true, "later": false}', '{"billing": "simple"}', null, gen_random_uuid(),
    '{"sells": "owner", "guessed": "inferred", "later": "owner"}', '{"billing": "owner"}', array['later'], 3);
end $$;
select is(pg_temp.setup_of('a'), '[{"answers": {"sells": true}, "levels": {"billing": "simple"}, "catalogue_version": 3}]'::jsonb,
  'what was said in the setup travels: no assumption, no open question, nobody and no day');
select is(pg_temp.setup_of('b'), '[]'::jsonb, 'a business without a setup states none');
select is(pg_temp.seen('b', 'setup_answers', jsonb_build_object('workspace_setup_journeys', pg_temp.setup_of('a'))), 'add:setup_answers', 'the preview names the answers');
do $$ begin perform set_config('deskilo.same.setup', pg_temp.bring('b', 'workspace_setup_journeys', pg_temp.setup_of('a'), 'merge'), false); end $$;
select is(current_setting('deskilo.same.setup') || pg_temp.journey('b'), '{"sells": true, "billing": "simple"} {"sells": "earlier", "billing": "earlier"}',
  'they arrive as earlier answers to look at, not as said by the owner');
select is(pg_temp.seen('b', 'setup_answers', jsonb_build_object('workspace_setup_journeys', pg_temp.setup_of('b'))), '', 'the same answers again change nothing');
do $$ begin
  perform public.setup_journey_store(pg_temp.id('a'), '{"sells": false}', '{"billing": "full"}', 1, gen_random_uuid(), '{"sells": "owner"}', '{"billing": "owner"}', null, 3);
  perform set_config('deskilo.same.setup', pg_temp.bring('b', 'workspace_setup_journeys', pg_temp.setup_of('a'), 'merge'), false);
end $$;
select is(current_setting('deskilo.same.setup') || pg_temp.journey('b'), '{"sells": false, "billing": "full"} {"sells": "earlier", "billing": "earlier"}',
  'a later version replaces answers nobody touched here');
do $$ begin
  perform public.setup_journey_store(pg_temp.id('b'), '{"sells": true}', '{"billing": "full"}', 2, gen_random_uuid(), '{"sells": "owner"}', '{"billing": "owner"}', null, 3);
end $$;
select is((select string_agg(pg_temp.bring('b', 'workspace_setup_journeys', pg_temp.setup_of('a'), m), ' ') from unnest(array['merge', 'mirror']) m), 'kept_here:setup_answers kept_here:setup_answers',
  'a business that answered for itself keeps its answers, and it is named');
select is(pg_temp.journey('b'), '{"sells": true, "billing": "full"} {"sells": "owner", "billing": "owner"}', 'they stand as they were');
select is((select e->'items'->0->>'reason' from jsonb_array_elements(public.configuration_change_set(pg_temp.id('b'), jsonb_build_object('tables', jsonb_build_object('workspace_setup_journeys', pg_temp.setup_of('a'))),
  array['setup_answers'], 'merge')->'entities') e), 'kept_here', 'and the preview says so too');
select throws_ok($q$select pg_temp.bring('c', 'workspace_setup_journeys', '[{"answers": {"who": "Anna"}, "levels": {}}]', 'merge')$q$, 'DKG11', null, 'an answer is yes or no: a text in its place is refused');
do $$ begin
  insert into public.members (workspace_id, user_id) values (pg_temp.id('c'), '00000000-0000-4000-8000-000000001467');
  perform pg_temp.as_user(7);
  perform set_config('deskilo.same.setup', pg_temp.bring('c', 'workspace_setup_journeys', '[{"answers": {"sells": true}, "levels": {}}]', 'merge'), false);
  perform pg_temp.as_user(6);
end $$;
select is(current_setting('deskilo.same.setup') || coalesce(pg_temp.journey('c'), ''), 'permission:setup_answers', 'who may not configure the business does not answer for it');
select is((public.template_publication_rules()->'setup_answers'->>'allowed'), 'true', 'they may be shared');

-- ── the answers of the setup are given to whoever may read them ──
do $$
declare v_rows jsonb := '[{"answers": {"sells": false}, "levels": {}}]'; v_same jsonb := pg_temp.setup_of('b');
begin
  update public.workspaces set role_permissions = coalesce(role_permissions, '{}'::jsonb) || '{"member": ["exportData"]}' where id in (pg_temp.id('a'), pg_temp.id('b'));
  perform set_config('deskilo.same.owner', (public.export_workspace_configuration(pg_temp.id('a'))->'tables' ? 'workspace_setup_journeys')::text, false);
  perform pg_temp.as_user(7);
  perform set_config('deskilo.same.rights', public.has_permission(pg_temp.id('a'), 'exportData') || ' ' || public.has_permission(pg_temp.id('a'), 'manageConfiguration'), false);
  perform set_config('deskilo.same.shown', (public.export_workspace_configuration(pg_temp.id('a'))->'tables')::text, false);
  perform set_config('deskilo.same.compared', public.configuration_change_set(pg_temp.id('b'), jsonb_build_object('tables', jsonb_build_object('workspace_setup_journeys', v_rows)), array['setup_answers'], 'merge')::text, false);
  perform set_config('deskilo.same.told', pg_temp.bring('b', 'workspace_setup_journeys', v_rows, 'merge') || ' ' || pg_temp.bring('b', 'workspace_setup_journeys', v_same, 'merge'), false);
  perform pg_temp.as_user(6);
end $$;
select is(current_setting('deskilo.same.rights'), 'true false', 'somebody who may export and may not configure');
select ok(current_setting('deskilo.same.shown')::jsonb ? 'services' and not current_setting('deskilo.same.shown')::jsonb ? 'workspace_setup_journeys', 'is given the export without the part of the setup, not with an empty one');
select is(current_setting('deskilo.same.owner'), 'true', 'which who configures the business is given');
select is((select e->'items' from jsonb_array_elements(current_setting('deskilo.same.compared')::jsonb->'entities') e),
  '[{"scope": "row", "op": "change", "key": "setup_answers", "before": null, "after": null, "attention": true, "reason": "kept_here"}]'::jsonb, 'the comparison says that the answers of here stay, and shows none of them');
select is(current_setting('deskilo.same.told'), 'kept_here:setup_answers kept_here:setup_answers', 'and answers alike whether the arriving ones are the same or not');

-- ── a file and back ──
-- a configuration in words: every key by the name of its row, the lists of names sorted, what another business has of its own left out
create or replace function pg_temp.told(p_config jsonb) returns jsonb language plpgsql as $$
declare v_text text := (p_config->'tables')::text; r record; v jsonb;
begin
  for r in select e.value->>'row_key' as k, t.key || '/' || coalesce(e.value->>'name', e.value->>'label', '') || coalesce(e.value->>'code', '') as n
             from jsonb_each(p_config->'tables') t, jsonb_array_elements(case when jsonb_typeof(t.value) = 'array' then t.value else '[]'::jsonb end) e where e.value ? 'row_key' loop
    v_text := replace(v_text, r.k, r.n);
  end loop;
  select jsonb_object_agg(t.key, case when t.key = 'floor_plan' or jsonb_typeof(t.value) <> 'array' then t.value else coalesce((
      select jsonb_agg(x.row order by x.row::text) from (
        select e.value || case when e.value ? 'rooms' then jsonb_build_object('rooms', (select jsonb_agg(m order by m) from jsonb_array_elements(e.value->'rooms') m)) else '{}'::jsonb end
                       || case when e.value ? 'activities' then jsonb_build_object('activities', (select jsonb_agg(m order by m) from jsonb_array_elements(e.value->'activities') m)) else '{}'::jsonb end as row
          from jsonb_array_elements(t.value) e) x), '[]'::jsonb) end) into v from jsonb_each(v_text::jsonb) t;
  return jsonb_build_object('tables', v, 'workspace', p_config->'workspace');
end $$;
-- the parts of two configurations that do not say the same
create or replace function pg_temp.unlike(p_one jsonb, p_two jsonb) returns text language sql as $$
  select coalesce(string_agg(s || '.' || coalesce(a.key, b.key), ',' order by s || '.' || coalesce(a.key, b.key)), '') from unnest(array['tables', 'workspace']) s,
    lateral jsonb_each(pg_temp.told(p_one)->s) a full join lateral jsonb_each(pg_temp.told(p_two)->s) b on b.key = a.key where a.value is distinct from b.value $$;
do $$
declare v_from uuid := pg_temp.id('c'); v_room uuid; v_cat uuid; v_class uuid; v_file jsonb;
begin
  delete from public.members where workspace_id = v_from and user_id = '00000000-0000-4000-8000-000000001467';
  perform public.store_setting(v_from, 'business.kind', to_jsonb((select code from public.business_kinds where active order by sort_order desc limit 1)), '', null);
  perform public.store_setting(v_from, 'sessions.cancel_deadline_hours', '7', '', null);
  insert into public.session_rooms (workspace_id, name, kind, capacity) values (v_from, 'Blue room', 'hall', 14), (v_from, 'Small room', 'hall', 4);
  insert into public.service_categories (workspace_id, code, label, session_cancel_hours) values (v_from, 'aerial_yoga', 'Aerial yoga', 5) returning id into v_cat;
  insert into public.service_category_rooms (workspace_id, category_id, room_id) select v_from, v_cat, r.id from public.session_rooms r where r.workspace_id = v_from;
  insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, session_max_places, session_waiting_list, category_id)
    values (v_from, 'Morning flow', 1800, 75, 'class', 12, 11, true, v_cat) returning id into v_class;
  insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as) values (v_from, 'First talk', 3000, 30, 'appointment');
  insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
    values (v_from, 'session_pass', 'Ten classes', 10, 180, array[v_cat], 15000, 'EUR');
  insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (v_from, 'mat_roll', 'Roll of mats', 'count', 12, 1);
  perform public.setup_journey_store(v_from, '{"sells": true}', '{"billing": "simple"}', null, gen_random_uuid(), '{"sells": "owner"}', '{"billing": "owner"}', null, 3);
  v_file := public.export_workspace_configuration(v_from);
  perform set_config('deskilo.same.file', v_file::text, false);
  perform set_config('deskilo.same.answer', public.import_workspace_configuration(pg_temp.id('d'), v_file, 'mirror')::text, false);
end $$;
select ok(jsonb_array_length(current_setting('deskilo.same.file')::jsonb->'tables'->'services') = 2 and jsonb_array_length(current_setting('deskilo.same.file')::jsonb->'tables'->'service_categories') > 0,
  'the file holds the classes and their activity');
select is(pg_temp.unlike(current_setting('deskilo.same.file')::jsonb, public.export_workspace_configuration(pg_temp.id('d'))), '', 'brought into another business and written out there, the file says the same');
select is(coalesce(current_setting('deskilo.same.answer')::jsonb->'refused', '[]'::jsonb), '[]'::jsonb, 'and nothing was left out');
select isnt(public.export_workspace_configuration(pg_temp.id('d'))->'tables'->'services'->0->>'row_key', current_setting('deskilo.same.file')::jsonb->'tables'->'services'->0->>'row_key', 'the rows have keys of their own there');

do $$ begin update public.services set duration_minutes = 60 where workspace_id = pg_temp.id('d') and name = 'First talk'; end $$;
select is(pg_temp.unlike(current_setting('deskilo.same.file')::jsonb, public.export_workspace_configuration(pg_temp.id('d'))), 'tables.services', 'one length changed there, and the comparison finds it');

-- ── from the test side to the real one ──
do $$
declare v_parts text[] := array['vat', 'business_kinds', 'setup_answers', 'business_settings', 'units', 'class_rooms', 'activities', 'services', 'passes'];
begin
  perform set_config('deskilo.same.real', public.create_workspace('Same c', 'FR', 'EUR', 'Europe/Paris', 'prod', false, null)::text, false);
  update public.workspaces set pair_id = '00000000-0000-4000-8000-0000000146f1',
         feature_flags = coalesce(feature_flags, '{}') || '{"sessions": true, "sessionPasses": true, "configurableSettings": true, "environmentPairs": true, "deployments": true}'
   where id in (pg_temp.id('c'), pg_temp.id('real'));
  perform set_config('deskilo.same.deployed', public.deploy_entities(pg_temp.id('c'), pg_temp.id('real'), v_parts)::text, false);
  perform set_config('deskilo.same.test', public.export_entities(pg_temp.id('c'), v_parts)::text, false);
  perform set_config('deskilo.same.there', public.export_entities(pg_temp.id('real'), v_parts)::text, false);
  perform set_config('deskilo.same.again', public.preview_deployment(pg_temp.id('c'), pg_temp.id('real'), v_parts)::text, false);
end $$;
select is(pg_temp.unlike(current_setting('deskilo.same.test')::jsonb, current_setting('deskilo.same.there')::jsonb), '', 'after a deployment the real side says the same as the test side');
select results_eq($q$select s.offered_as, s.price_cents, s.category, p.name, p.price_minor, p.active from public.services s
    join public.session_entitlement_products p on p.workspace_id = s.workspace_id and s.category_id = any (p.category_ids) where s.workspace_id = pg_temp.id('real') and s.name = 'Morning flow'$q$,
  $q$values ('class'::text, 1800, 'Aerial yoga'::text, 'Ten classes'::text, 15000::bigint, true)$q$, 'the class and the pass for its activity are there, priced and open');
select is((select coalesce(string_agg((e->>'key') || ' ' || (i->>'op') || ' ' || (i->>'key'), ','), '') from jsonb_array_elements(current_setting('deskilo.same.again')::jsonb->'entities') e, jsonb_array_elements(e->'items') i), '',
  'and a second deployment has nothing left to do');
select is((select string_agg((snapshot->'tables' ? 'workspace_setup_journeys')::text || (before->'tables' ? 'workspace_setup_journeys')::text, ',') from public.deployments where to_workspace_id = pg_temp.id('real')), 'falsefalse',
  'the record of a deployment, which more people read, keeps no answer of the setup');

select * from finish();
rollback;
