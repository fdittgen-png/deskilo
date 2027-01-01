-- SPDX-License-Identifier: AGPL-3.0-or-later
-- A configuration used in a running business switches on what it has on and switches nothing off, with every configuration the
-- app brings along; a business that is being made, its test business and the other side of a deployment take the functions as
-- they are. Whoever may change the configuration previews and uses a saved one without the right to export; exporting,
-- deploying and changing a role are still refused to them. Rolled back.
begin;
select plan(31);

create function pg_temp.u(p text default 'a1') returns uuid language sql immutable as $$ select ('00000000-0000-4000-8000-0000001588' || p)::uuid $$;
create function pg_temp.id(p text) returns uuid language sql as $$ select nullif(current_setting('t.' || p, true), '')::uuid $$;
-- [p_sql] as the person [p_who]: what it answers, or the code of its refusal
create function pg_temp.does(p_who text, p_sql text) returns jsonb language plpgsql as $f$
declare v jsonb;
begin
  perform set_config('request.jwt.claims', json_build_object('sub', pg_temp.u(p_who), 'role', 'authenticated', 'aal', 'aal2')::text, true);
  execute 'set local role authenticated';
  begin execute p_sql into v;
  exception when others then v := to_jsonb('ERR ' || sqlstate || ' ' || sqlerrm); end;
  reset role;
  perform set_config('request.jwt.claims', '', true);
  return v;
end $f$;
insert into auth.users (id, instance_id, aud, role, email, encrypted_password, email_confirmed_at, created_at, updated_at)
select pg_temp.u(w), '00000000-0000-0000-0000-000000000000', 'authenticated', 'authenticated', 'off-' || w || '@deskilo.test', '', now(), now(), now() from unnest(array['a1', 'a2']) w;

create function pg_temp.flags(p_ws uuid) returns jsonb language sql as $$ select public.resolved_feature_flags(feature_flags) from public.workspaces where id = p_ws $$;
create function pg_temp.differ(a jsonb, b jsonb, p_from boolean) returns text language sql as $$
  select coalesce(string_agg(k.key, ',' order by k.key collate "C"), 'none') from jsonb_each(a) k where k.value = to_jsonb(p_from) and b -> k.key is distinct from k.value $$;
create function pg_temp.built_in(p_key text) returns uuid language sql as $$ select id from public.workspace_templates where key = p_key and owner_workspace_id is null $$;
create function pg_temp.business(p_name text, p_environment text, p_twin boolean, p_template uuid) returns uuid language sql as $$
  select (pg_temp.does('a1', format('select to_jsonb(public.create_workspace_once(gen_random_uuid(), %L, ''FR'', ''EUR'', ''Europe/Paris'', %L, %L, null, %L))', p_name, p_environment, p_twin, p_template)) #>> '{}')::uuid $$;
create function pg_temp.shows(p_who text, p_ws uuid, p_template uuid, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.does(p_who, format('select public.preview_workspace_template(%L, %L, %s)', p_ws, p_template, p_groups)) $$;
create function pg_temp.takes_it(p_who text, p_ws uuid, p_template uuid, p_groups text default 'null') returns jsonb language sql as $$
  select pg_temp.does(p_who, format('select public.apply_workspace_template(%L, %L, %s)', p_ws, p_template, p_groups)) $$;
-- the row of a preview about the functions
create function pg_temp.switched(p jsonb) returns jsonb language sql as $$
  select i from jsonb_path_query(p, '$.groups[*].items[*] ? (@.key == "feature_flags")') i $$;

-- ── a studio at work takes the roles of a freelancer ──
select set_config('t.studio', pg_temp.business('Studio at work', 'dev', false, pg_temp.built_in('ready_studio'))::text, true);
select is(pg_temp.flags(pg_temp.id('studio')) ->> 'sessions', 'true', 'the studio has classes');
select set_config('deskilo.feature_marks', 'write', true);
update public.workspaces set feature_flags = feature_flags || '{"workspaceLibrary": true, "customRoles": true, "customerItemCodes": true, "stockManagement": false, "customerItemCodesWithoutNeeds": true}' where id = pg_temp.id('studio');
select set_config('deskilo.feature_marks', '', true);
create temp table before as select pg_temp.flags(pg_temp.id('studio')) as flags;
select set_config('t.seen', pg_temp.shows('a1', pg_temp.id('studio'), pg_temp.built_in('ready_freelancer'), 'array[''roles_access'']')::text, true);
select is(pg_temp.differ(pg_temp.switched(current_setting('t.seen')::jsonb) -> 'before', pg_temp.switched(current_setting('t.seen')::jsonb) -> 'after', true), 'none',
  'the preview switches nothing off');
select isnt(pg_temp.differ(pg_temp.switched(current_setting('t.seen')::jsonb) -> 'after', pg_temp.switched(current_setting('t.seen')::jsonb) -> 'before', true), 'none',
  'and says what comes on');
select ok(pg_temp.takes_it('a1', pg_temp.id('studio'), pg_temp.built_in('ready_freelancer'), 'array[''roles_access'']') ? 'applied_entities', 'the part is taken');
select is(pg_temp.differ(flags, pg_temp.flags(pg_temp.id('studio')), true), 'none', 'nothing the studio works with is off') from before;
select is(pg_temp.flags(pg_temp.id('studio')) - 'sessions', (pg_temp.switched(current_setting('t.seen')::jsonb) -> 'after') - 'sessions', 'it has what the preview said');
select is((select feature_flags ->> 'customerItemCodesWithoutNeeds' from public.workspaces where id = pg_temp.id('studio')), 'true', 'a function that works without its needs goes on doing so');
select is(pg_temp.switched(pg_temp.shows('a1', pg_temp.id('studio'), pg_temp.built_in('ready_freelancer'), 'array[''roles_access'']')), null, 'the next preview has no function to switch');

-- ── something the template brought is switched off here: offered again, and marked ──
select set_config('t.one', (select f.key from before b, jsonb_each(pg_temp.flags(pg_temp.id('studio'))) f where f.value = 'true' and b.flags -> f.key = 'false' order by f.key collate "C" limit 1), true);
update public.workspaces set feature_flags = feature_flags || jsonb_build_object(current_setting('t.one'), false) where id = pg_temp.id('studio');
select is((select concat_ws(' ', i ->> 'customized', pg_temp.differ(i -> 'after', i -> 'before', true) ~ current_setting('t.one')) from pg_temp.switched(
  pg_temp.shows('a1', pg_temp.id('studio'), pg_temp.built_in('ready_freelancer'), 'array[''roles_access'']')) i), 'true t', 'what was switched off here is offered as customized here');

-- ── every configuration the app brings along, in the same studio ──
create temp table taken (key text primary key, went_off text, missing text, answer jsonb);
do $$
declare t public.workspace_templates; v_before jsonb; v_theirs jsonb; v jsonb;
begin
  for t in select * from public.workspace_templates where owner_workspace_id is null order by key loop
    v_before := pg_temp.flags(pg_temp.id('studio'));
    v := pg_temp.takes_it('a1', pg_temp.id('studio'), t.id);
    v_theirs := public.imported_feature_flags(coalesce(t.configuration -> 'workspace' -> 'feature_flags', '{}'));
    insert into taken select t.key, pg_temp.differ(v_before, pg_temp.flags(pg_temp.id('studio')), true),
      (select coalesce(string_agg(f.key, ','), 'none') from jsonb_each(coalesce(t.configuration -> 'workspace' -> 'feature_flags', '{}')) f
        where f.value = 'true' and public.feature_effective_in(v_theirs, f.key) and not public.feature_effective_in((select feature_flags from public.workspaces where id = pg_temp.id('studio')), f.key)), v;
  end loop;
end $$;
select cmp_ok((select count(*)::int from taken where answer ? 'applied_entities'), '>=', 8, 'every configuration is used');
select is((select count(*) from taken where not answer ? 'applied_entities'), 0::bigint, 'none is refused');
select is((select string_agg(key || ' ' || went_off, ', ') from taken where went_off <> 'none'), null, 'none switches a function off');
select is((select string_agg(key || ' ' || missing, ', ') from taken where missing <> 'none'), null, 'what each has on works afterwards');
select is(pg_temp.flags(pg_temp.id('studio')) ->> 'customRoles', 'true', 'what none of them names stays as well');

-- ── a switch whose ground is missing in the configuration does not come ──
select set_config('t.bare', pg_temp.business('Bare', 'dev', false, null)::text, true);
update public.workspaces set feature_flags = feature_flags || '{"moneyTab": false, "invoicing": false, "kioskMode": false}' where id = pg_temp.id('bare');
do $$ begin perform pg_temp.does('a1', format('select public.import_workspace_configuration(%L, ''{"workspace": {"feature_flags": {"moneyTab": false, "invoicing": true, "kioskMode": true}}}'', ''merge'')', pg_temp.id('bare'))); end $$;
select is(pg_temp.flags(pg_temp.id('bare')) ->> 'invoicing', 'false', 'invoices do not come from a configuration in which they do not work');

-- ── a business that is being made, and its test business, have exactly the functions of the configuration ──
select set_config('t.fresh', pg_temp.business('Fresh freelancer', 'prod', true, pg_temp.built_in('ready_freelancer'))::text, true);
select is((select string_agg(pg_temp.differ(x.theirs, pg_temp.flags(w.id) - 'environmentPairs', true) || ' ' || pg_temp.differ(x.theirs, pg_temp.flags(w.id) - 'environmentPairs', false), ', ')
    from public.workspaces s join public.workspaces w on w.pair_id = s.pair_id,
      (select public.imported_feature_flags(configuration -> 'workspace' -> 'feature_flags') - 'environmentPairs' as theirs from public.workspace_templates where id = pg_temp.built_in('ready_freelancer')) x
   where s.id = pg_temp.id('fresh')), 'none none, none none', 'both have the functions of the configuration, no more and no fewer');
select is(current_setting('deskilo.being_made', true), '', 'afterwards the business counts as running');

-- ── a deployment still switches off what the source has off ──
select set_config('t.test', (select w.id::text from public.workspaces s join public.workspaces w on w.pair_id = s.pair_id and w.id <> s.id where s.id = pg_temp.id('fresh')), true);
update public.workspaces set feature_flags = feature_flags || '{"deployments": true, "sessions": true}' where id = pg_temp.id('fresh');
update public.workspaces set feature_flags = feature_flags || '{"deployments": true, "sessions": false}' where id = pg_temp.id('test');
select ok(pg_temp.does('a1', format('select public.deploy_entities(%L, %L, array[''features''])', pg_temp.id('test'), pg_temp.id('fresh'))) ? 'id', 'the functions are deployed');
select is(pg_temp.flags(pg_temp.id('fresh')) ->> 'sessions', 'false', 'and what the source has off is off');

-- ── who may change the configuration, and not export it ──
update public.workspaces set feature_flags = feature_flags || '{"customRoles": true, "deployments": true}' where id = pg_temp.id('studio');
insert into public.members (workspace_id, user_id, is_owner, is_admin, status) values (pg_temp.id('studio'), pg_temp.u('a2'), false, false, 'active');
insert into public.workspace_roles (workspace_id, key, permissions, names, sort_order) values (pg_temp.id('studio'), 'setter', array['manageConfiguration'], '{"en": "Setter"}', 1);
insert into public.workspace_role_members (workspace_id, role_id, member_id)
select r.workspace_id, r.id, m.id from public.workspace_roles r join public.members m on m.workspace_id = r.workspace_id and m.user_id = pg_temp.u('a2') where r.workspace_id = pg_temp.id('studio') and r.key = 'setter';
select is(pg_temp.does('a2', format('select to_jsonb(concat_ws('' '', public.has_permission(%1$L, ''manageConfiguration''), public.has_permission(%1$L, ''exportData'')))', pg_temp.id('studio'))) #>> '{}', 't f', 'the person may configure and not export');
select is((select string_agg(t.key || ' ' || (pg_temp.shows('a2', pg_temp.id('studio'), t.id) #>> '{}'), ', ') from public.workspace_templates t
   where t.owner_workspace_id is null and not pg_temp.shows('a2', pg_temp.id('studio'), t.id) ? 'groups'), null, 'every configuration is previewed');
create temp table parts as select t.key, g ->> 'group' as part, t.id from public.workspace_templates t, jsonb_array_elements(pg_temp.shows('a1', pg_temp.id('studio'), t.id) -> 'groups') g where t.owner_workspace_id is null;
select is((select string_agg(key || ' ' || part || ' ' || (answer #>> '{}'), ', ') from (select key, part, pg_temp.takes_it('a2', pg_temp.id('studio'), id, format('array[%L]', part)) as answer from parts) x
   where not answer ? 'applied_entities'), null, 'every part of each is taken');
select is((select concat_ws(' ', jsonb_typeof(a.change_set), a.before ->> 'unavailable') from public.workspace_template_applications a
   where a.workspace_id = pg_temp.id('studio') and a.applied_by = pg_temp.u('a2') order by a.applied_at desc, a.id limit 1), 'array only an owner exports the configuration',
  'the record says what changed, and that what stood before was not theirs to take');
select set_config('t.own', pg_temp.does('a1', format('select to_jsonb(public.save_workspace_as_template(%L, ''own_studio'', ''Own'', '''', ''private''))', pg_temp.id('studio'))) #>> '{}', true);
update public.workspaces set role_permissions = coalesce(role_permissions, '{}') || '{"member": ["viewCalendar"]}' where id = pg_temp.id('studio');
select is(left(pg_temp.takes_it('a2', pg_temp.id('studio'), pg_temp.id('own'), 'array[''roles_access'']') #>> '{}', 4), 'ERR ', 'a part that changes a role is refused to them');
select is(left(pg_temp.does('a2', format('select public.export_workspace_configuration(%L)', pg_temp.id('studio'))) #>> '{}', 9) || ' ' ||
          left(pg_temp.does('a2', format('select public.export_entities(%L, array[''roles''])', pg_temp.id('studio'))) #>> '{}', 9), 'ERR DKN01 ERR DKN01', 'and so is the configuration itself');
select is(left(pg_temp.does('a2', format('select public.configuration_state(%L)', pg_temp.id('studio'))) #>> '{}', 9) || ' ' ||
          left(pg_temp.does('a2', format('select public.configuration_state_of(%L, array[''roles''])', pg_temp.id('studio'))) #>> '{}', 9), 'ERR 42501 ERR 42501', 'the functions that read it for the preview answer nobody else');

-- ── the preview of a file says what will be, and what was only to who may export ──
create function pg_temp.file(p_who text) returns jsonb language sql as $$
  select i from jsonb_path_query(pg_temp.does(p_who, format('select public.preview_workspace_configuration(%L, ''{"workspace": {"city": "Lyon"}}'', ''mirror'')', pg_temp.id('studio'))), '$.entities[*].items[*] ? (@.key == "city")') i $$;
select is(pg_temp.file('a1') -> 'after', '"Lyon"'::jsonb, 'the owner sees the change');
select is((pg_temp.file('a1') ? 'before')::text || ' ' || (pg_temp.file('a2') ->> 'after') || ' ' || (pg_temp.file('a2') ? 'before')::text, 'true Lyon false', 'the other person sees what will be');
select is(pg_temp.does('a2', format('select public.import_workspace_configuration(%L, ''{"workspace": {"city": "Lyon"}}'', ''mirror'')', pg_temp.id('studio'))), '{}'::jsonb, 'the import answers what it left out, and nothing else');
select is((select city from public.workspaces where id = pg_temp.id('studio')), 'Lyon', 'and wrote it');

-- ── comparing the two sides of a deployment shows what stands there, so it needs the right to export ──
select is(left(pg_temp.does('a2', format('select public.preview_deployment(%L, %L, array[''identity''])', pg_temp.id('test'), pg_temp.id('fresh'))) #>> '{}', 4), 'ERR ', 'a deployment is not previewed by them');

select * from finish();
rollback;
