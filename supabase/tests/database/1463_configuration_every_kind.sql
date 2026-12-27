-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A studio saved and started again in another business has the same activities, classes, passes and rules, and no
-- person. The other business has another currency, its own tax rates and an unrelated room of the same name.
begin;
select plan(35);

create or replace function pg_temp.act_as(p_user uuid) returns void language plpgsql as $act$
begin
  perform set_config('request.jwt.claims', json_build_object('sub', p_user, 'role', 'authenticated')::text, true);
  execute 'set local role authenticated';
end
$act$;
create or replace function pg_temp.id(p text) returns uuid language sql as $$ select current_setting('deskilo.kind.' || p)::uuid $$;
create or replace function pg_temp.setting(p text, p_key text) returns jsonb language sql as $$
  select value from public.setting_values where workspace_id = pg_temp.id(p) and key = p_key and valid_to is null $$;
-- the entries of an answer with this code, by name
create or replace function pg_temp.named(p_result jsonb, p_code text) returns text language sql as $$
  select coalesce(string_agg((e->>'entity') || ':' || coalesce(e->>'name', ''), ',' order by ((e->>'entity') || ':' || coalesce(e->>'name', '')) collate "C"), '')
    from jsonb_array_elements(coalesce(p_result->'refused', '[]'::jsonb)) e where e->>'code' = p_code
$$;
grant execute on all functions in schema pg_temp to authenticated;

insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select ('00000000-0000-4000-8000-00000000146' || n)::uuid, '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated',
       'every-kind-' || n || '@deskilo.test', '', now(), now(), now() from generate_series(4, 5) n;
update public.profiles set display_name = 'Mireille Castagnou' where id = '00000000-0000-4000-8000-000000001464';

select pg_temp.act_as('00000000-0000-4000-8000-000000001464');
do $$ begin perform set_config('deskilo.kind.studio', public.create_workspace('Studio Un', 'FR', 'EUR', 'Europe/Paris', 'dev', false, null)::text, false); end $$;
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001465');
do $$ begin perform set_config('deskilo.kind.other', public.create_workspace('Other Two', 'GB', 'GBP', 'Europe/London', 'dev', false, null)::text, false); end $$;
reset role;

update public.workspaces set feature_flags = coalesce(feature_flags, '{}') || '{"workspaceLibrary": true, "sessions": true, "sessionPasses": true, "configurableSettings": true}'
 where id in (pg_temp.id('studio'), pg_temp.id('other'));

do $$
declare s uuid := pg_temp.id('studio'); v_room uuid; v_cat uuid; v_class uuid;
begin
  perform public.store_setting(s, 'business.kind', to_jsonb((select code from public.business_kinds where active order by sort_order limit 1)), '', null);
  perform public.store_setting(s, 'sessions.cancel_deadline_hours', '7', '', null);
  insert into public.session_rooms (workspace_id, name, kind, capacity) values (s, 'Blue room', 'hall', 14) returning id into v_room;
  insert into public.session_rooms (workspace_id, name, capacity) values (s, 'Small room', 4);
  insert into public.service_categories (workspace_id, code, label, session_cancel_hours) values (s, 'aerial_yoga', 'Aerial yoga', 5) returning id into v_cat;
  insert into public.service_category_rooms (workspace_id, category_id, room_id)
    select s, v_cat, r.id from public.session_rooms r where r.workspace_id = s;
  insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as, usual_capacity, session_max_places, session_waiting_list, category_id)
    values (s, 'Morning flow', 1800, 75, 'class', 12, 11, true, v_cat) returning id into v_class;
  insert into public.services (workspace_id, name, price_cents, duration_minutes, offered_as) values (s, 'First talk', 3000, 30, 'appointment');
  insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency)
    values (s, 'session_pass', 'Ten classes', 10, 180, array[v_cat], 15000, 'EUR');
  insert into public.workspace_units (workspace_id, code, label, dimension, factor_num, factor_den) values (s, 'mat_roll', 'Roll of mats', 'count', 12, 1);
  insert into public.services (workspace_id, name, price_cents, active) values (s, 'Later offer', 900, false);
  -- an activity the other business has too, as its own, and a pass that is only for it
  insert into public.service_categories (workspace_id, code, label, session_cancel_hours) values (s, 'pilates_here', 'Pilates', 9) returning id into v_cat;
  insert into public.session_entitlement_products (workspace_id, kind, name, sessions, validity_days, category_ids, price_minor, currency, active)
    values (s, 'session_pass', 'Pilates pass', 5, 90, array[v_cat], 7000, 'EUR', false);
  insert into public.service_categories (workspace_id, code, label, session_cancel_hours) values (pg_temp.id('other'), 'pilates_own', 'Pilates', 1);
  -- the other business: a room of the same name, its own rate
  insert into public.session_rooms (workspace_id, name, capacity) values (pg_temp.id('other'), 'Blue room', 3);
  insert into public.vat_rates (workspace_id, label, percent, category, is_default) values (pg_temp.id('other'), 'Own rate', 20, 'S', false);
end $$;

select pg_temp.act_as('00000000-0000-4000-8000-000000001464');
do $$ begin perform set_config('deskilo.kind.tpl', public.save_workspace_as_template(pg_temp.id('studio'), 'studio', 'A studio', '', 'public')::text, false); end $$;
reset role;

select ok((select configuration::text !~* 'castagnou|every-kind-4|teacher' from public.workspace_templates where id = pg_temp.id('tpl')), 'the saved configuration names no person');
select ok((select not configuration::text like any (array(select '%' || x || '%' from (
    select id::text x from public.services where workspace_id = pg_temp.id('studio') union all select id::text from public.session_rooms where workspace_id = pg_temp.id('studio')
    union all select id::text from public.service_categories where workspace_id = pg_temp.id('studio') union all select pg_temp.id('studio')::text) i))
  from public.workspace_templates where id = pg_temp.id('tpl')), 'and no id of the business');

select pg_temp.act_as('00000000-0000-4000-8000-000000001465');
do $$ begin
  perform set_config('deskilo.kind.needs', public.template_local_needs(pg_temp.id('tpl'))::text, false);
  perform set_config('deskilo.kind.preview', public.preview_workspace_template(pg_temp.id('other'), pg_temp.id('tpl'), null)::text, false);
  perform set_config('deskilo.kind.first', public.apply_workspace_template(pg_temp.id('other'), pg_temp.id('tpl'))::text, false);
end $$;
reset role;

select pg_temp.act_as('00000000-0000-4000-8000-000000001465');
select is(public.inspect_workspace_template(pg_temp.id('tpl'))->>'status', 'ok', 'the inspection knows every field of it');
reset role;
select is((select e->'names' from jsonb_array_elements(current_setting('deskilo.kind.needs')::jsonb) e where e->>'slot' = 'class_teacher'),
  '["First talk", "Morning flow"]'::jsonb, 'who teaches is a local need, and it names the offers');
select is((select string_agg((e->>'currency') || ' ' || (e->>'route'), ', ' order by e->>'route') from jsonb_array_elements(current_setting('deskilo.kind.needs')::jsonb) e where e->>'slot' = 'prices'),
  'EUR /services, EUR /sessions/products', 'the prices are a local need with their currency, those of the services and those of the passes each where they are set');
select ok(current_setting('deskilo.kind.preview') like '%"clash"%', 'the preview names the room of the same name as a clash');
select is(pg_temp.named(current_setting('deskilo.kind.first')::jsonb, 'clash'), 'activities:Pilates,class_rooms:Blue room', 'and so does the answer');
select results_eq($q$select name, capacity from public.session_rooms where workspace_id = pg_temp.id('other') order by name collate "C"$q$,
  $q$values ('Blue room'::text, 3), ('Small room', 4)$q$, 'the unrelated room is as it was, the other room arrived');
select results_eq($q$select c.session_cancel_hours, r.name from public.service_categories c join public.service_category_rooms l on l.category_id = c.id
    join public.session_rooms r on r.id = l.room_id where c.workspace_id = pg_temp.id('other') and r.workspace_id = c.workspace_id and c.label = 'Aerial yoga'$q$,
  $q$values (5, 'Small room'::text)$q$, 'the activity has its rule and the room that arrived');
select results_eq($q$select s.offered_as, s.duration_minutes, s.usual_capacity, s.session_max_places, s.session_waiting_list, s.category
    from public.services s where s.workspace_id = pg_temp.id('other') and s.name = 'Morning flow'$q$,
  $q$values ('class'::text, 75, 12, 11, true, 'Aerial yoga'::text)$q$, 'a class arrives as a class, with its length, places, rules and activity');
select results_eq($q$select p.kind, p.sessions, p.validity_days, p.currency, c.label from public.session_entitlement_products p
    join public.service_categories c on c.workspace_id = p.workspace_id and c.id = any (p.category_ids) where p.workspace_id = pg_temp.id('other') and p.name = 'Ten classes'$q$,
  $q$values ('session_pass'::text, 10, 180, 'GBP'::text, 'Aerial yoga'::text)$q$, 'the pass arrives for the activity that arrived');
select is((select array_agg(price_cents || ':' || active order by name) from public.services where workspace_id = pg_temp.id('other') and offered_as is not null),
  array['0:false', '0:false'], 'no price changes its currency: it stays empty and the offer waits');
select is((select array_agg(name || ':' || price_minor || ':' || active order by name) from public.session_entitlement_products where workspace_id = pg_temp.id('other') and name = 'Ten classes'), array['Ten classes:0:false'], 'nor that of a pass');
select is(pg_temp.named(current_setting('deskilo.kind.first')::jsonb, 'currency') like '%passes:Ten classes%services:Morning flow%', true, 'each open price is named');
select is((select factor_num from public.workspace_units where workspace_id = pg_temp.id('other') and code = 'mat_roll'), 12::bigint, 'the own unit arrives');
select is(pg_temp.setting('other', 'sessions.cancel_deadline_hours'), '7'::jsonb, 'the setting arrives');
select is(pg_temp.setting('other', 'business.kind'), pg_temp.setting('studio', 'business.kind'), 'the kind of business arrives');
select is((select count(*)::int from public.session_practitioners where workspace_id = pg_temp.id('other')), 0, 'and no teacher');

-- renamed here, renamed otherwise in the next version, applied twice
update public.session_rooms set name = 'Quiet corner' where workspace_id = pg_temp.id('other') and name = 'Small room';
update public.session_rooms set name = 'Studio B', capacity = 6 where workspace_id = pg_temp.id('studio') and name = 'Small room';
select pg_temp.act_as('00000000-0000-4000-8000-000000001464');
do $$ begin perform public.save_workspace_as_template(pg_temp.id('studio'), 'studio', 'A studio', '', 'public'); end $$;
reset role;
select pg_temp.act_as('00000000-0000-4000-8000-000000001465');
do $$ begin
  perform set_config('deskilo.kind.second', public.apply_workspace_template(pg_temp.id('other'), pg_temp.id('tpl'))::text, false);
  perform set_config('deskilo.kind.third', public.apply_workspace_template(pg_temp.id('other'), pg_temp.id('tpl'))::text, false);
end $$;
reset role;
select is(pg_temp.named(current_setting('deskilo.kind.second')::jsonb, 'changed_here'), 'class_rooms:Studio B', 'a name changed on both sides is one conflict');
select is(pg_temp.named(current_setting('deskilo.kind.third')::jsonb, 'changed_here'), '', 'and is not raised again');
select results_eq($q$select name, capacity from public.session_rooms where workspace_id = pg_temp.id('other') order by name collate "C"$q$,
  $q$values ('Blue room'::text, 3), ('Quiet corner', 6)$q$, 'the name of here stays, the new size arrives, no second room');
select is((select count(*)::int from public.session_entitlement_products where workspace_id = pg_temp.id('other') and name = 'Ten classes'), 1, 'no second pass');
select is((select count(*)::int from public.services where workspace_id = pg_temp.id('other') and offered_as is not null), 2, 'no second class');

-- ── an offer that waits is not switched on by a later version ──
select is((select e->'after'->>'active' from jsonb_path_query(current_setting('deskilo.kind.preview')::jsonb, 'strict $.**') e
            where jsonb_typeof(e) = 'object' and e->>'key' = 'Morning flow' and e->>'op' = 'add' limit 1), 'false', 'the preview says that an offer without a price arrives switched off');
select results_eq($q$select active, cardinality(category_ids) from public.session_entitlement_products where workspace_id = pg_temp.id('other') and name = 'Pilates pass'$q$,
  $q$values (false, 0)$q$, 'a pass whose activity did not arrive waits switched off');
-- its owner prices the pass and chooses the activity; the next version sells both offers
update public.session_entitlement_products set price_minor = 4000, category_ids = array(select id from public.service_categories where workspace_id = pg_temp.id('other') and code = 'pilates_own')
 where workspace_id = pg_temp.id('other') and name = 'Pilates pass';
update public.session_entitlement_products set active = true where workspace_id = pg_temp.id('studio') and name = 'Pilates pass';
update public.services set active = true where workspace_id = pg_temp.id('studio') and name = 'Later offer';
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-000000001464', 'role', 'authenticated')::text, true);
do $$ begin
  perform set_config('deskilo.kind.rows', public.export_workspace_configuration(pg_temp.id('studio'))->>'tables', false);
  perform public.save_workspace_as_template(pg_temp.id('studio'), 'studio', 'A studio', '', 'public');
end $$;
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-000000001465', 'role', 'authenticated')::text, true);
do $$ begin perform public.apply_workspace_template(pg_temp.id('other'), pg_temp.id('tpl')); end $$;
select results_eq($q$select price_cents, active from public.services where workspace_id = pg_temp.id('other') and name = 'Later offer'$q$,
  $q$values (0, false)$q$, 'a later version does not switch on an offer that has no price here');
select results_eq($q$select p.price_minor, p.active, c.code from public.session_entitlement_products p join public.service_categories c on c.id = any (p.category_ids)
    where p.workspace_id = pg_temp.id('other') and p.name = 'Pilates pass'$q$,
  $q$values (4000::bigint, false, 'pilates_own'::text)$q$, 'nor a pass whose activity is not known here, and the price and the activity chosen here stay');
select is((select jsonb_path_query_array(public.configuration_row_decide(pg_temp.id('other'), 'session_entitlement_products', e, m), '$.set.keyvalue().key')
             from jsonb_array_elements(current_setting('deskilo.kind.rows')::jsonb->'session_entitlement_products') e where e->>'name' = 'Pilates pass'),
  '[]'::jsonb, format('%s: the decision the preview reads writes nothing of it either', m)) from (values ('merge'), ('mirror')) v(m);
update public.services set price_cents = 700 where workspace_id = pg_temp.id('other') and name = 'Later offer';
select is((select public.configuration_row_decide(pg_temp.id('other'), 'services', e, 'mirror')->'set'->'active'
             from jsonb_array_elements(current_setting('deskilo.kind.rows')::jsonb->'services') e where e->>'name' = 'Later offer'),
  'true'::jsonb, 'with a price set here the offer may be switched on');

-- ── closing a setting asks for its right, like writing one ──
insert into public.members (workspace_id, user_id, person_id)
select pg_temp.id('other'), m.user_id, m.person_id from public.members m where m.workspace_id = pg_temp.id('studio') and m.user_id = '00000000-0000-4000-8000-000000001464';
select set_config('request.jwt.claims', json_build_object('sub', '00000000-0000-4000-8000-000000001464', 'role', 'authenticated')::text, true);
select ok(not public.has_permission(pg_temp.id('other'), 'workspaceSettings'), 'somebody without the right to change settings');
do $$ begin perform set_config('deskilo.kind.closed', public.configuration_settings_import(pg_temp.id('other'), '{}', '[]', 'mirror')::text, false); end $$;
select is(pg_temp.setting('other', 'sessions.cancel_deadline_hours'), '7'::jsonb, 'does not close one with a configuration that leaves it out');
select ok(current_setting('deskilo.kind.closed')::jsonb @> '[{"entity": "business_settings", "code": "permission", "name": "sessions.cancel_deadline_hours"}]', 'and the answer names it');

-- a person in a text is refused, and nobody writes the memory
update public.services set description = 'With Mireille Castagnou' where workspace_id = pg_temp.id('studio') and name = 'Morning flow';
select pg_temp.act_as('00000000-0000-4000-8000-000000001464');
select throws_ok($q$select public.save_workspace_as_template(pg_temp.id('studio'), 'studio', 'A studio', '', 'public')$q$, 'DKG11', null, 'a text that names a person is refused');
select throws_ok($q$delete from public.configuration_row_origins$q$, '42501', null, 'nobody writes where a row came from');
reset role;
select * from finish();
rollback;
