-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- Who chose a switch, on every way. One inner function writes the switches of a business and leaves, in the same transaction,
-- one row in configuration_choice_events: who, when, from where, and only the switches that changed. Every way goes through it
-- and names its source: by hand, a kind, the setup in the app, the setup through an assistant, a saved configuration, a file,
-- the creation, a deployment. The setup through an assistant also stores the levels it chose, as the setup in the app does.
-- An app of the last release calls the same functions with the same arguments and gets the same answers. When its setup writes
-- the switches with set_feature_flags, the row says "by hand": nobody can know better. A level an assistant chose has the
-- source "inferred", which that app does not know: it shows such a level as chosen earlier.

-- The definition p_def with the one place that matches p_pattern written as p_new; null unless there is exactly one.
-- Installations hold older functions with other line breaks and comments than these files, so a place is named by the
-- words of its code.
create or replace function pg_temp.place_replace(p_def text, p_pattern text, p_new text)
returns text language plpgsql as $f$
begin
  if (select count(*) from regexp_matches(p_def, p_pattern, 'gi')) is distinct from 1 then return null; end if;
  return regexp_replace(p_def, p_pattern, p_new, 'i');
end;
$f$;
revoke execute on function pg_temp.place_replace(text, text, text) from public, anon;

-- Two rows of one transaction have the same time: their place tells which came last.
-- audience: all row readers
alter table public.configuration_choice_events add column place bigint generated always as identity;
comment on column public.configuration_choice_events.place is
  'The order the rows were written in, for rows of the same transaction.';

-- Writes the switches of a business: p_flags over the stored ones, or in their place with p_replace, as long as the stored ones
-- still are what p_expected says. Leaves one row with p_source and the switches that really change; none when none does. It asks
-- for no right: its caller does.
create or replace function public.feature_flags_write(
  p_workspace uuid, p_flags jsonb, p_expected jsonb, p_source jsonb, p_request uuid default null, p_replace boolean default false)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_word text;
  v_key text;
  v_value jsonb;
  v_current jsonb;
  v_next jsonb;
  v_changed jsonb;
  v_stale text[];
begin
  if p_flags is null or jsonb_typeof(p_flags) <> 'object' then
    raise exception 'feature flags must be an object' using errcode = 'DKN02', detail = 'feature_flags';
  end if;
  if p_expected is not null and jsonb_typeof(p_expected) <> 'object' then
    raise exception 'expected feature flags must be an object' using errcode = 'DKN02', detail = 'feature_flags';
  end if;
  for v_word, v_key, v_value in
    select '', f.key, f.value from jsonb_each(p_flags) f
    union all select 'expected ', x.key, x.value from jsonb_each(coalesce(p_expected, '{}'::jsonb)) x loop
    if v_key !~ '^[A-Za-z][A-Za-z0-9]{0,63}$' then
      raise exception 'unknown feature key %', v_key using errcode = 'DKN02', detail = 'feature_key';
    end if;
    if jsonb_typeof(v_value) <> 'boolean' then
      raise exception '%feature % must be true or false', v_word, v_key using errcode = 'DKN02', detail = 'feature_flags';
    end if;
  end loop;

  -- The lock is the atomicity: the comparison and the merge happen on the same row version, and a concurrent writer waits here.
  select coalesce(feature_flags, '{}'::jsonb) into v_current from public.workspaces where id = p_workspace for update;
  if not found then
    raise exception 'unknown workspace' using errcode = 'DKN02', detail = 'workspace';
  end if;
  if p_expected is not null then
    select coalesce(array_agg(e.key order by e.key), '{}'::text[]) into v_stale
      from jsonb_each(p_expected) e
     where public.feature_raw(v_current, e.key) is distinct from (e.value)::boolean;
    if cardinality(v_stale) > 0 then
      -- the same write again: the row already holds every value it writes, so its answer is the row
      if not exists (select 1 from jsonb_each(p_flags) f
                      where public.feature_raw(v_current, f.key) is distinct from (f.value)::boolean) then
        return v_current;
      end if;
      raise exception using
        errcode = 'DK409',
        message = format('the features changed since they were read: %s', array_to_string(v_stale, ', '));
    end if;
  end if;

  update public.workspaces
     set feature_flags = case when p_replace then p_flags else v_current || p_flags end
   where id = p_workspace
  returning feature_flags into v_next;

  -- compared as resolved: a stored "off" where nothing was stored and nothing was on is no change a person would see
  select jsonb_object_agg(n.key, jsonb_build_object(
           'before', v_current -> n.key, 'before_present', v_current ? n.key,
           'after', v_next -> n.key, 'after_present', v_next ? n.key)) into v_changed
    from jsonb_each(public.resolved_feature_flags(v_next)) n
    left join jsonb_each(public.resolved_feature_flags(v_current)) o on o.key = n.key
   where n.value is distinct from coalesce(o.value, 'false'::jsonb);
  if v_changed is not null then
    -- a request that already left its row (sent again after somebody else changed the switches) gets a number of its own
    if p_request is null or exists (select 1 from public.configuration_choice_events e
                                     where e.workspace_id = p_workspace and e.request_id = p_request and e.stage = 'flags') then
      p_request := gen_random_uuid();
    end if;
    insert into public.configuration_choice_events
      (workspace_id, request_id, stage, outcome, actor_user_id, source, changed, target_fingerprint)
    values (p_workspace, p_request, 'flags', 'applied', auth.uid(), p_source, v_changed, md5(v_next::text));
  end if;
  return v_next;
end $$;
revoke execute on function public.feature_flags_write(uuid, jsonb, jsonb, jsonb, uuid, boolean) from public, anon, authenticated;

-- By hand on Features, and every older app whatever page it is on.
-- restates 0765
create or replace function public.set_feature_flags(p_workspace_id uuid, p_flags jsonb, p_expected jsonb default null)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only an owner changes the features' using errcode = 'DKN01';
  end if;
  return public.feature_flags_write(p_workspace_id, p_flags, p_expected, '{"source": "by_hand"}'::jsonb);
end $$;
revoke execute on function public.set_feature_flags(uuid, jsonb, jsonb) from public, anon;
grant execute on function public.set_feature_flags(uuid, jsonb, jsonb) to authenticated;

-- setup_journey_store: the write of setup_journey_write, with its question for the right to configure. Whether an assistant's
-- session may write is not asked here: its caller does. A level may also be assumed: chosen by an assistant.
do $patch$
declare
  v_def text := pg_get_functiondef(
    'public.setup_journey_write(uuid, jsonb, jsonb, integer, uuid, jsonb, jsonb, text[], integer)'::regprocedure);
begin
  v_def := pg_temp.place_replace(v_def, 'function\s+public\.setup_journey_write\s*\(', 'FUNCTION public.setup_journey_store(');
  v_def := pg_temp.place_replace(v_def, 'perform\s+public\.mcp_require_native\(\);\s*', '');
  v_def := pg_temp.place_replace(v_def, 'array\[''owner'', ''kind'', ''recommendation'', ''earlier''\]',
    'array[''owner'', ''kind'', ''recommendation'', ''inferred'', ''earlier'']');
  v_def := pg_temp.place_replace(v_def, 'a level comes from the owner, a kind, a recommendation or earlier',
    'a level comes from the owner, a kind, a recommendation, an assumption or earlier');
  if v_def is null then
    raise exception 'setup_journey_write is not written as this file expects it' using errcode = 'XX000';
  end if;
  execute v_def;
end $patch$;
revoke execute on function public.setup_journey_store(uuid, jsonb, jsonb, integer, uuid, jsonb, jsonb, text[], integer)
  from public, anon, authenticated;

-- Saves the answers and levels of the setup for the app; an assistant's session never saves them by itself.
-- restates 1137
create or replace function public.setup_journey_write(
  p_workspace_id uuid, p_answers jsonb, p_levels jsonb, p_expected_version integer, p_request_id uuid,
  p_answer_sources jsonb, p_level_sources jsonb, p_undecided text[], p_catalogue_version integer)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
begin
  perform public.mcp_require_native();
  return public.setup_journey_store(p_workspace_id, p_answers, p_levels, p_expected_version, p_request_id,
                                    p_answer_sources, p_level_sources, p_undecided, p_catalogue_version);
end $$;
revoke execute on function public.setup_journey_write(uuid, jsonb, jsonb, integer, uuid, jsonb, jsonb, text[], integer)
  from public, anon, authenticated;

-- The setup through an assistant, once the person said yes: the switches and the levels together, as the setup in the app. The
-- answers stay as they are, with their sources; a level that changes was chosen by the assistant, so it is assumed. The person the
-- assistant acts for needs the right to configure, beside what the operation asks.
-- restates 0761
create or replace function public.mcp_op_apply_setup_levels(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path to 'public' as $$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, public.setup_level_arguments());
  v jsonb;
  v_levels jsonb;
  j public.workspace_setup_journeys;
begin
  if v_refusal is not null then return v_refusal; end if;
  v := public.setup_levels_plan(c.workspace_id, p_args);
  if jsonb_array_length(v->'gaps') > 0 then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  if v->'flags' = '{}'::jsonb then
    return public.mcp_outcome('completed', jsonb_build_object('unchanged', true, 'changes', '[]'::jsonb,
      'levels', v->'current'));
  end if;
  select coalesce(jsonb_object_agg(e->>'process', e->>'level'), '{}'::jsonb) into v_levels
    from jsonb_array_elements(v->'current') e;
  select v_levels || coalesce(jsonb_object_agg(e->>'process', e->>'to'), '{}'::jsonb) into v_levels
    from jsonb_array_elements(v->'changes') e;
  if auth.uid() is null or not public.has_permission(c.workspace_id, 'manageConfiguration') then
    perform public.refuse('DKN01', null, 'only an owner changes the features');
  end if;
  begin
    perform public.feature_flags_write(c.workspace_id, v->'flags', v->'expected', '{"source": "setup_assistant"}'::jsonb,
                                       c.request_id);
    select * into j from public.workspace_setup_journeys where workspace_id = c.workspace_id for update;
    perform public.setup_journey_store(c.workspace_id, coalesce(j.answers, '{}'::jsonb), v_levels, j.version,
      coalesce(c.request_id, gen_random_uuid()), null,
      -- a level that stays keeps its source, and an unknown one stays unknown
      (select coalesce(jsonb_object_agg(l.key, case when l.value = j.levels -> l.key then j.level_sources -> l.key
                                                    else '"inferred"'::jsonb end)
                         filter (where l.value is distinct from j.levels -> l.key or j.level_sources ? l.key), '{}'::jsonb)
         from jsonb_each(v_levels) l),
      null, null);
  exception when sqlstate 'DK409' or sqlstate '40001' then
    return public.mcp_outcome('conflict', null, 'confirmation_stale');
  end;
  return public.mcp_outcome('completed', jsonb_build_object('changes', v->'changes',
    'switch_on', v->'switch_on', 'switch_off', v->'switch_off',
    'levels', public.setup_current_levels(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id))));
end $$;
revoke execute on function public.mcp_op_apply_setup_levels(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- Every other way, at the place where it writes the switches: function, place, what stands there now.
do $patch$
declare
  v_def text;
  v_step record;
begin
  for v_step in
    select * from (values
      -- the setup in the app
      (1, 'public.apply_setup_levels_v1(uuid, jsonb, jsonb, jsonb, jsonb, integer, uuid, jsonb, jsonb, text[], integer)',
       'public\.set_feature_flags\(p_workspace_id, p_flags, p_expected\)',
       'public.feature_flags_write(p_workspace_id, p_flags, p_expected, ''{"source": "setup"}''::jsonb, p_request_id)'),
      -- the settings of a file: one that changes switches needs the right to configure, asked before anything is written
      (2, 'public.import_workspace_settings_v1(uuid, uuid, text, text, text, jsonb, jsonb, jsonb, jsonb, integer, jsonb, jsonb, text[], integer)',
       'update public\.workspaces\s+set country_code = upper\(p_country\),',
       'if p_flags is not null and p_flags <> ''{}''::jsonb and not public.has_permission(p_workspace_id, ''manageConfiguration'') then
    perform public.refuse(''DKN01'', ''{"field": "feature_flags"}''::jsonb, ''only an owner changes the features'');
  end if;
  update public.workspaces
     set country_code = upper(p_country),'),
      (3, 'public.import_workspace_settings_v1(uuid, uuid, text, text, text, jsonb, jsonb, jsonb, jsonb, integer, jsonb, jsonb, text[], integer)',
       'public\.set_feature_flags\(p_workspace_id, p_flags, null\)',
       'public.feature_flags_write(p_workspace_id, p_flags, null, ''{"source": "file"}''::jsonb, p_request_id)'),
      -- the kind: the inner function leaves the row about the switches; a kind that changes none says so itself
      (4, 'public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text)',
       'public\.set_feature_flags\(p_workspace, p_flags, p_expected\)',
       'public.feature_flags_write(p_workspace, p_flags, p_expected, v_source, p_request_id)'),
      (5, 'public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text)',
       'for v_key in select jsonb_object_keys\(p_flags\) loop.*v_changed,\s*md5\(v_flags_after::text\)\);',
       'v_flags_outcome := case when exists (select 1 from public.configuration_choice_events e
      where e.workspace_id = p_workspace and e.request_id = p_request_id and e.stage = ''flags'') then ''applied'' else ''no_change'' end;
    if v_flags_outcome = ''no_change'' then
      insert into public.configuration_choice_events
        (workspace_id, request_id, stage, outcome, actor_user_id, source, target_fingerprint)
      values (p_workspace, p_request_id, ''flags'', ''no_change'', auth.uid(), v_source, md5(v_flags_after::text));
    end if;'),
      (6, 'public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text)',
       'select coalesce\(feature_flags, ''\{\}''::jsonb\) into v_flags_before from public\.workspaces where id = p_workspace;\s*', ''),
      (7, 'public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text)',
       'v_flags_before jsonb;\s*', ''),
      (8, 'public.apply_business_kind_v1(uuid, uuid, text, text, integer, text, jsonb, jsonb, text)',
       'v_changed jsonb := ''\{\}''::jsonb;\s*v_key text;\s*', ''),
      -- a file, a deployment, or what the caller says it is; the switches of a file take the place of the stored ones
      (9, 'public.import_workspace_configuration(uuid, jsonb, text)',
       'feature_flags = case when v_ws \? ''feature_flags'' then public\.imported_feature_flags\(v_ws->''feature_flags''\) else w\.feature_flags end,\s*', ''),
      (10, 'public.import_workspace_configuration(uuid, jsonb, text)',
       'update public\.workspaces w set\s',
       'if v_ws ? ''feature_flags'' then
    perform public.feature_flags_write(p_workspace_id, public.imported_feature_flags(v_ws->''feature_flags''), null,
      coalesce(nullif(current_setting(''deskilo.choice_source'', true), '''')::jsonb,
               jsonb_build_object(''source'', case when coalesce(current_setting(''deskilo.deploying'', true), '''') = ''''
                                                 then ''file'' else ''deployment'' end)),
      null, true);
  end if;
  update public.workspaces w set
'),
      -- a saved configuration, with its name and version
      (11, 'public.apply_workspace_template(uuid, uuid, text[])',
       'v_imported := public\.import_workspace_configuration\(',
       'perform set_config(''deskilo.choice_source'', jsonb_build_object(''source'', ''saved_configuration'', ''key'', v_tpl.key,
      ''name'', v_tpl.name, ''version'', v_tpl.template_version)::text, true);
    v_imported := public.import_workspace_configuration('),
      (12, 'public.apply_workspace_template(uuid, uuid, text[])',
       '(''tables'', v_tables\), ''merge''\);)',
       '\1
    perform set_config(''deskilo.choice_source'', '''', true);'),
      -- the creation of a business, of its twin, and of a house of an organisation
      (13, 'public.create_workspace(text, text, text, text, text, boolean, jsonb)',
       'pair_id,\s*feature_flags\)(\s*values \([^;]*coalesce\(p_environment, ''dev''\), v_pair), v_flags\)\s*returning id into ws_id;',
       'pair_id)\1)
  returning id into ws_id;
  if v_flags <> ''{}''::jsonb then
    perform public.feature_flags_write(ws_id, v_flags, null, ''{"source": "creation"}''::jsonb);
  end if;'),
      (14, 'public.create_workspace(text, text, text, text, text, boolean, jsonb)',
       'pair_id,\s*feature_flags\)(\s*values \([^;]*v_other, v_pair), v_flags\)\s*returning id into twin_id;',
       'pair_id)\1)
    returning id into twin_id;
    if v_flags <> ''{}''::jsonb then
      perform public.feature_flags_write(twin_id, v_flags, null, ''{"source": "creation"}''::jsonb);
    end if;'),
      (15, 'public.create_workspace_once(uuid, text, text, text, text, text, boolean, jsonb, uuid)',
       'update public\.workspaces w\s+set feature_flags = coalesce\(w\.feature_flags, ''\{\}''::jsonb\) \|\| ''\{"environmentPairs": true\}''::jsonb\s+from public\.workspaces s\s+where',
       'perform public.feature_flags_write(w.id, ''{"environmentPairs": true}''::jsonb, null, ''{"source": "creation"}''::jsonb)
      from public.workspaces w cross join public.workspaces s
     where'),
      (16, 'public.create_workspace_twin(uuid)',
       'perform public\.import_workspace_configuration\(twin_id, public\.export_workspace_configuration\(p_workspace_id\), ''mirror''\);',
       'perform set_config(''deskilo.choice_source'', ''{"source": "creation"}'', true);
  perform public.import_workspace_configuration(twin_id, public.export_workspace_configuration(p_workspace_id), ''mirror'');
  perform set_config(''deskilo.choice_source'', '''', true);'),
      (17, 'public.create_organisation_house_once(uuid, text, text, text, text, text, uuid)',
       'update public\.workspaces set feature_flags = coalesce\(feature_flags, ''\{\}''::jsonb\) \|\| v_flags\s+where id = v_house;',
       'perform public.feature_flags_write(v_house, public.feature_flags_without_marks(v_flags), null, ''{"source": "creation"}''::jsonb);'),
      -- by hand, on the page of the public profile and on the one of the assistants
      (18, 'public.save_workspace_public_page(uuid, jsonb, boolean, text)',
       'update public\.workspaces set feature_flags=feature_flags \|\| jsonb_build_object\(''publicListings'',p_published\) where id=p_workspace;',
       'perform public.feature_flags_write(p_workspace, jsonb_build_object(''publicListings'', p_published), null,
  ''{"source": "by_hand", "place": "public_page"}''::jsonb);'),
      (19, 'public.set_workspace_mcp_access(uuid, boolean, boolean)',
       'update public\.workspaces set feature_flags = v_current \|\| jsonb_build_object\(''mcpAccess'', p_enabled\)\s+where id = p_workspace_id;',
       'perform public.feature_flags_write(p_workspace_id, jsonb_build_object(''mcpAccess'', p_enabled), null,
      ''{"source": "by_hand", "place": "assistant_access"}''::jsonb);')
    ) s(step, function_name, found, written) order by step
  loop
    v_def := pg_temp.place_replace(pg_get_functiondef(v_step.function_name::regprocedure), v_step.found, v_step.written);
    if v_def is null then
      raise exception 'step %: % does not write the switches where this file expects it', v_step.step, v_step.function_name
        using errcode = 'XX000';
    end if;
    execute v_def;
  end loop;
end $patch$;

-- Who chose each switch of a business: for every function the last row that touched it, for whoever may see Features. A function
-- whose switch is no longer what that row left is not in the answer. Who did it is named to whoever may see the members, while that
-- person still is one.
create or replace function public.feature_choices_v1(p_workspace uuid)
returns jsonb language plpgsql stable security definer set search_path to 'public' as $$
declare
  v_flags jsonb;
begin
  perform public.command_actor(p_workspace, 'manageConfiguration', null, 'only an owner sees who chose the features');
  select public.resolved_feature_flags(coalesce(feature_flags, '{}'::jsonb)) into v_flags
    from public.workspaces where id = p_workspace;
  return jsonb_build_object('choices', (
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object(
             'key', c.key, 'on', v_flags -> c.key, 'at', c.created_datetime, 'source', c.source ->> 'source',
             'place', c.source ->> 'place', 'kind', c.source ->> 'kind', 'name', c.source ->> 'name',
             'version', coalesce(c.source -> 'version', c.source -> 'profile_version'),
             'by', case when c.source ->> 'source' = 'by_hand'
                         and (c.actor_user_id = auth.uid() or public.has_permission(p_workspace, 'manageMembers'))
                        then (select nullif(p.display_name, '') from public.profiles p
                               where p.id = c.actor_user_id
                                 and exists (select 1 from public.members m
                                              where m.workspace_id = p_workspace and m.user_id = p.id
                                                and m.status in ('active', 'paused'))) end)) order by c.key), '[]'::jsonb)
      from (select distinct on (k.key) k.key, k.value, e.created_datetime, e.source, e.actor_user_id
              from public.configuration_choice_events e cross join lateral jsonb_each(e.changed) k
             where e.workspace_id = p_workspace and e.stage = 'flags' and e.outcome = 'applied'
             order by k.key, e.place desc) c
     where v_flags ? c.key and coalesce(nullif(c.value -> 'after', 'null'::jsonb), v_flags -> c.key) = v_flags -> c.key));
end $$;
revoke execute on function public.feature_choices_v1(uuid) from public, anon;
grant execute on function public.feature_choices_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1417);
