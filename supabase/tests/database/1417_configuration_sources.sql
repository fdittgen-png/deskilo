-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Who chose a switch, on every way: each way that changes the switches of a business leaves one row with its source, in the
-- same transaction; the same again leaves no second one, a refused change leaves no switch and no row, and another business
-- reads nothing. The setup through an assistant leaves what the setup in the app leaves. Rolled back.
begin;
select no_plan();

insert into auth.users(id,instance_id,aud,role,email,encrypted_password,email_confirmed_at,created_at,updated_at)
select ('00000000-0000-4000-8000-0000005471'||suffix)::uuid,'00000000-0000-0000-0000-000000000000',
 'authenticated','authenticated',suffix||'@who-chose.test','',now(),now(),now()
  from unnest(array['a1','a2','a3']) suffix;
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags)
select ('00000000-0000-4000-8000-0000005471'||b)::uuid, 'Who chose '||b, 'DE','EUR','Europe/Berlin',
       '00000000-0000-4000-8000-0000005471a1','dev','{}'
  from unnest(array['b1','b2','b3','b4']) b;
insert into public.members(workspace_id,user_id,is_owner,is_admin,status)
select ('00000000-0000-4000-8000-0000005471'||b)::uuid, '00000000-0000-4000-8000-0000005471a1', true, true, 'active'
  from unnest(array['b1','b2','b3','b4']) b;
insert into public.members(workspace_id,user_id,is_owner,is_admin,status) values
 ('00000000-0000-4000-8000-0000005471b3','00000000-0000-4000-8000-0000005471a2',false,false,'active');
-- the same answers before: one said by the owner, one whose source nobody knows
insert into public.workspace_setup_journeys (workspace_id, answers, levels, answer_sources, version)
select ('00000000-0000-4000-8000-0000005471'||b)::uuid, '{"issue_invoices": true, "pay_online": false}', '{"presentation": "none"}',
       '{"issue_invoices": "owner"}', 4
  from unnest(array['b1','b2']) b;

create function pg_temp.as_user(p_suffix text, p_client text default null) returns void language sql as $$
  select set_config('request.jwt.claims', jsonb_strip_nulls(jsonb_build_object(
    'sub', '00000000-0000-4000-8000-0000005471' || p_suffix, 'role', 'authenticated', 'client_id', p_client))::text, true)
$$;
create function pg_temp.ws(p_suffix text) returns uuid language sql immutable as $$
  select ('00000000-0000-4000-8000-0000005471' || p_suffix)::uuid
$$;
create function pg_temp.flags(p_suffix text) returns jsonb language sql as $$
  select feature_flags from public.workspaces where id = pg_temp.ws(p_suffix)
$$;
create function pg_temp.raw(p_suffix text, p_key text) returns boolean language sql as $$
  select public.feature_raw(pg_temp.flags(p_suffix), p_key)
$$;
-- The setup through an assistant, as the person's yes in the app runs it.
create function pg_temp.assistant(p_suffix text, p_args jsonb, p_request uuid) returns jsonb language sql as $$
  select public.mcp_op_apply_setup_levels(
    jsonb_populate_record(null::public.mcp_call_context, jsonb_build_object('workspace_id', pg_temp.ws(p_suffix),
      'operation', 'apply_setup_levels', 'request_id', p_request)), p_args)
$$;
-- The rows about switches of a business: how many, and the source of the last.
create function pg_temp.rows(p_suffix text) returns int language sql as $$
  select count(*)::int from public.configuration_choice_events where workspace_id = pg_temp.ws(p_suffix) and stage = 'flags'
$$;
create function pg_temp.err(p_sql text) returns text language plpgsql as $$
begin execute p_sql; return null; exception when others then return sqlstate; end $$;

-- the setup in the app, then the same choice through an assistant in a business like it
select pg_temp.as_user('a1');
select set_config('t.plan', public.setup_levels_plan(pg_temp.ws('b1'), '{"presentation": "public"}')::text, true);
select set_config('t.levels', (select jsonb_object_agg(e ->> 'process', e ->> 'level') || '{"presentation": "public"}'
  from jsonb_array_elements(current_setting('t.plan')::jsonb -> 'current') e)::text, true);
select is(public.apply_setup_levels_v1(pg_temp.ws('b1'), current_setting('t.plan')::jsonb -> 'flags',
    current_setting('t.plan')::jsonb -> 'expected', '{"issue_invoices": true, "pay_online": false}',
    current_setting('t.levels')::jsonb, 4, '00000000-0000-4000-8000-000000547101',
    '{"issue_invoices": "owner"}', '{"presentation": "owner"}') ->> 'status', 'applied', 'the setup in the app is applied');
select pg_temp.as_user('a1', 'assistant');
select is(pg_temp.assistant('b2', '{"presentation": "public"}', '00000000-0000-4000-8000-000000547102') ->> 'status', 'completed',
  'the setup through an assistant is applied');
select is(
  (select jsonb_build_object('answers', j.answers, 'levels', j.levels, 'flags', pg_temp.flags('b2'))
     from public.workspace_setup_journeys j where j.workspace_id = pg_temp.ws('b2')),
  (select jsonb_build_object('answers', j.answers, 'levels', j.levels, 'flags', pg_temp.flags('b1'))
     from public.workspace_setup_journeys j where j.workspace_id = pg_temp.ws('b1')),
  'the setup through an assistant and the setup in the app leave the same answers, levels and switches');
select is((select j.answer_sources from public.workspace_setup_journeys j where j.workspace_id = pg_temp.ws('b2')),
  '{"issue_invoices": "owner"}'::jsonb, 'what the owner said stays said by the owner, and an unknown source stays unknown');
select is((select j.level_sources ->> 'presentation' from public.workspace_setup_journeys j where j.workspace_id = pg_temp.ws('b2')),
  'inferred', 'the level an assistant chose is assumed, never said by the owner');
select ok(not exists (select 1 from public.workspace_setup_journeys j, jsonb_each_text(j.level_sources) s
                       where j.workspace_id = pg_temp.ws('b2') and s.value = 'owner'), 'no level of an assistant counts as said');
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b1') and stage = 'flags'), array['1', 'setup'], 'the setup in the app leaves one row');
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b2') and stage = 'flags'), array['1', 'setup_assistant'],
  'the setup through an assistant leaves one row');
select is((select changed from public.configuration_choice_events where workspace_id = pg_temp.ws('b2') and stage = 'flags'),
  (select changed from public.configuration_choice_events where workspace_id = pg_temp.ws('b1') and stage = 'flags'),
  'and both name the same switches');
select is((select array_agg(k order by k) from public.configuration_choice_events, jsonb_object_keys(changed) k
            where workspace_id = pg_temp.ws('b1') and stage = 'flags'),
  (select array_agg(k order by k) from jsonb_object_keys(current_setting('t.plan')::jsonb -> 'flags') k),
  'only the switches that changed');
select is(pg_temp.assistant('b2', '{"presentation": "public"}', '00000000-0000-4000-8000-000000547103') -> 'data' ->> 'unchanged', 'true',
  'the same again changes nothing');
select is(pg_temp.rows('b2'), 1, 'and leaves no second row');
select is(pg_temp.err($$select public.setup_journey_write(pg_temp.ws('b2'), '{}', '{}', 5, gen_random_uuid(), null, null, null, null)$$) is not null,
  true, 'an assistant still never saves the setup by itself');
select is(pg_temp.err($$select public.feature_choices_v1(pg_temp.ws('b2'))$$), 'DKN01', 'nor reads who chose');

-- by hand on Features
select pg_temp.as_user('a1');
select set_config('t.before', pg_temp.raw('b3', 'invoicing')::text, true);
select public.set_feature_flags(pg_temp.ws('b3'), jsonb_build_object('invoicing', not pg_temp.raw('b3', 'invoicing'),
  'moneyTab', pg_temp.raw('b3', 'moneyTab')));
select is((select array[count(*)::text, min(source ->> 'source'), min(changed::text)] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b3') and stage = 'flags'),
  array['1', 'by_hand', (select changed::text from public.configuration_choice_events where workspace_id = pg_temp.ws('b3'))],
  'a switch by hand leaves one row');
select is((select array_agg(k) from public.configuration_choice_events, jsonb_object_keys(changed) k where workspace_id = pg_temp.ws('b3')),
  array['invoicing'], 'with the switch that changed, and not the one that stayed');
select public.set_feature_flags(pg_temp.ws('b3'), jsonb_build_object('invoicing', pg_temp.raw('b3', 'invoicing')));
select is(pg_temp.rows('b3'), 1, 'the same write again leaves no second row');
select is(pg_temp.err($$select public.set_feature_flags(pg_temp.ws('b3'), '{"stockManagement": true}',
  jsonb_build_object('invoicing', not pg_temp.raw('b3', 'invoicing')))$$), 'DK409', 'a change on moved switches is refused');
select is(array[pg_temp.raw('b3', 'stockManagement')::text, pg_temp.rows('b3')::text], array['false', '1'],
  'and leaves no switch and no row');
select is((select array[c ->> 'source', c ->> 'on', c ->> 'by'] from jsonb_array_elements(public.feature_choices_v1(pg_temp.ws('b3')) -> 'choices') c
            where c ->> 'key' = 'invoicing'),
  array['by_hand', pg_temp.raw('b3', 'invoicing')::text,
        (select display_name from public.profiles where id = '00000000-0000-4000-8000-0000005471a1')],
  'the reading answers the source, the state and who');

-- the setup when the switches moved: neither the switches nor the journey, and no row
select is(public.apply_setup_levels_v1(pg_temp.ws('b1'), '{"stockManagement": true}', '{"stockManagement": true}', '{}', '{}', 5,
  '00000000-0000-4000-8000-000000547104') ->> 'refusal', 'flags_moved', 'a setup on moved switches is refused');
select is(pg_temp.rows('b1'), 1, 'and leaves no row');
select is(public.apply_setup_levels_v1(pg_temp.ws('b1'), '{"stockManagement": true}', null, '{}', '{}', 1,
  '00000000-0000-4000-8000-000000547105') ->> 'refusal', 'journey_moved', 'a setup on a moved journey is refused');
select is(array[pg_temp.raw('b1', 'stockManagement')::text, pg_temp.rows('b1')::text], array['false', '1'],
  'its switches and its row are gone with it');

-- the public page and the assistant's access: by hand, on their own page
select public.save_workspace_public_page(pg_temp.ws('b3'), '{"host_type": "company"}', true);
select public.save_workspace_public_page(pg_temp.ws('b3'), '{"host_type": "company"}', true);
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b3') and source ->> 'place' = 'public_page'), array['1', 'by_hand'],
  'publishing the page twice leaves one row');
select public.set_workspace_mcp_access(pg_temp.ws('b3'), not pg_temp.raw('b3', 'mcpAccess'));
select public.set_workspace_mcp_access(pg_temp.ws('b3'), pg_temp.raw('b3', 'mcpAccess'));
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b3') and source ->> 'place' = 'assistant_access'), array['1', 'by_hand'],
  'switching assistants on or off leaves one row');

-- the kind: its own two rows, the switches named once
select is(public.apply_business_kind_v1(pg_temp.ws('b4'), '00000000-0000-4000-8000-000000547106', k.code, '', k.profile_version,
    k.profile_digest, '{"stockManagement": true}') ->> 'flags_stage', 'applied', 'a kind is applied')
  from public.business_kinds k where k.code = 'freelancer';
select is((select array[count(*)::text, min(source ->> 'source'), min(source ->> 'kind')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b4') and stage = 'flags'), array['1', 'business_kind', 'freelancer'],
  'a kind leaves one row about switches, with its name');

-- a file, then a saved configuration with its name and version
select public.import_workspace_configuration(pg_temp.ws('b4'), '{"workspace": {"feature_flags": {"stockManagement": true, "purchases": true}}}', 'merge');
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = pg_temp.ws('b4') and stage = 'flags' and source ->> 'source' <> 'business_kind'), array['1', 'file'],
  'a file leaves one row');
select ok(not exists (select 1 from public.configuration_choice_events, jsonb_object_keys(changed) k
                       where workspace_id = pg_temp.ws('b4') and source ->> 'source' = 'file' and k = 'stockManagement'),
  'a switch the file leaves as it was is not in it');
select public.import_workspace_configuration(pg_temp.ws('b4'), '{"workspace": {"feature_flags": {"stockManagement": true, "purchases": true}}}', 'merge');
select is(pg_temp.rows('b4'), 2, 'the same file again leaves no second row');

select set_config('t.template', (select id::text from public.workspace_templates where key = 'association_fr' and owner_workspace_id is null), true);
select public.apply_workspace_template(pg_temp.ws('b3'), current_setting('t.template')::uuid);
select is((select e.source from public.configuration_choice_events e
            where e.workspace_id = pg_temp.ws('b3') and e.stage = 'flags' and e.source ->> 'source' = 'saved_configuration'),
  (select jsonb_build_object('source', 'saved_configuration', 'key', t.key, 'name', t.name, 'version', t.template_version)
     from public.workspace_templates t where t.id = current_setting('t.template')::uuid),
  'a saved configuration leaves one row with its name and version');
select set_config('t.rows', pg_temp.rows('b3')::text, true);
select public.apply_workspace_template(pg_temp.ws('b3'), current_setting('t.template')::uuid);
select is(pg_temp.rows('b3'), current_setting('t.rows')::int, 'the same one again leaves no second row');

-- a business created with its switches
select set_config('t.new', public.create_workspace_once('00000000-0000-4000-8000-000000547107', 'Created', 'DE', 'EUR', 'Europe/Berlin',
  'dev', true, '{"invoicing": true, "moneyTab": true, "stockManagement": true}', null)::text, true);
select is((select array[count(*)::text, min(source ->> 'source')] from public.configuration_choice_events
            where workspace_id = current_setting('t.new')::uuid and stage = 'flags' and changed ? 'stockManagement'), array['1', 'creation'],
  'the creation leaves one row with the switches it brought');
select is((select count(*)::int from public.configuration_choice_events e join public.workspaces w on w.id = e.workspace_id
             join public.workspaces s on s.pair_id = w.pair_id where s.id = current_setting('t.new')::uuid and changed ? 'stockManagement'), 2,
  'and so does its twin');
select ok(public.feature_raw(w.feature_flags, 'environmentPairs') and public.feature_raw(w.feature_flags, 'stockManagement'),
  'the switches are stored as before') from public.workspaces w where w.id = current_setting('t.new')::uuid;

-- a file that changes switches needs the right to configure; one without switches needs the right to its settings only
insert into public.workspaces(id,name,country_code,currency_code,timezone,created_by,environment,feature_flags,role_permissions)
values(pg_temp.ws('b5'),'Settings only','DE','EUR','Europe/Berlin','00000000-0000-4000-8000-0000005471a1','dev','{}','{"admin": ["workspaceSettings"]}');
insert into public.members(workspace_id,user_id,is_owner,is_admin,status) values
 (pg_temp.ws('b5'),'00000000-0000-4000-8000-0000005471a1',true,true,'active'),
 (pg_temp.ws('b5'),'00000000-0000-4000-8000-0000005471a2',false,true,'active');
create function pg_temp.place(p_suffix text) returns text language sql as $$
  select concat_ws('|', country_code, currency_code, timezone, public.feature_raw(feature_flags, 'stockManagement')::text, pg_temp.rows(p_suffix)::text)
    from public.workspaces where id = pg_temp.ws(p_suffix)
$$;
select pg_temp.as_user('a2');
select is(array[public.has_permission(pg_temp.ws('b5'), 'workspaceSettings'), public.has_permission(pg_temp.ws('b5'), 'manageConfiguration')],
  array[true, false], 'a member who may change the settings and not the features');
select is(pg_temp.err($$select public.import_workspace_settings_v1(pg_temp.ws('b5'), '00000000-0000-4000-8000-000000547110', 'CH', 'CHF',
  'Europe/Zurich', null, '{"stockManagement": true}')$$), 'DKN01', 'a file that changes switches needs the right to configure');
select is(pg_temp.place('b5'), 'DE|EUR|Europe/Berlin|false|0', 'and a refused file leaves the switches, the country, the currency and the time zone');
select is(pg_temp.err($$select public.import_workspace_settings_v1(pg_temp.ws('b5'), '00000000-0000-4000-8000-000000547111', 'CH', 'CHF',
  'Europe/Zurich', null, '{}')$$), null, 'the same file without switches goes through');
select is(pg_temp.place('b5'), 'CH|CHF|Europe/Zurich|false|0', 'with its settings, and no row about switches');
select pg_temp.as_user('a2', 'assistant');
select is(pg_temp.err($$select pg_temp.assistant('b5', '{"presentation": "public"}', '00000000-0000-4000-8000-000000547112')$$), 'DKN01',
  'the setup through an assistant needs the right of the person to configure');
select is(array[(select count(*)::int from public.workspace_setup_journeys where workspace_id = pg_temp.ws('b5')), pg_temp.rows('b5')],
  array[0, 0], 'and a refused one leaves no level and no row');
select pg_temp.as_user('a1', 'assistant');
select is(pg_temp.assistant('b5', '{"presentation": "public"}', '00000000-0000-4000-8000-000000547113') ->> 'status', 'completed',
  'the same through the assistant of the owner is applied');

-- who may read, and whose rows
select pg_temp.as_user('a1');
select is((select count(*)::int from jsonb_array_elements(public.feature_choices_v1(pg_temp.ws('b3')) -> 'choices') c
            where c ->> 'key' = 'stockManagement'), 0, 'a business reads only its own rows');
select pg_temp.as_user('a2');
select is(pg_temp.err($$select public.feature_choices_v1(pg_temp.ws('b3'))$$), 'DKN01', 'an ordinary member reads nothing');
select pg_temp.as_user('a3');
select is(pg_temp.err($$select public.feature_choices_v1(pg_temp.ws('b3'))$$), 'DKN01', 'another business reads nothing');
select ok(not has_function_privilege('authenticated', p.oid, 'execute') and not has_function_privilege('anon', p.oid, 'execute'),
  p.proname || ' is called by no app and no assistant')
  from pg_proc p where p.pronamespace = 'public'::regnamespace and p.proname in ('feature_flags_write', 'setup_journey_store');

select * from finish();
rollback;
