-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.apply_workspace_template(p_workspace_id uuid, p_key text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_tpl public.workspace_templates;
begin
  if auth.uid() is null or not public.is_owner_of(p_workspace_id) then
    raise exception 'only an owner configures a workspace from a template';
  end if;
  select * into v_tpl from public.workspace_templates
   where key = p_key and owner_workspace_id is null;
  if not found then raise exception 'unknown template %', p_key; end if;
  return public.merge_floor_plan(p_workspace_id, v_tpl.floor_plan);
end $function$

CREATE OR REPLACE FUNCTION public.apply_workspace_template(p_workspace_id uuid, p_template_id uuid, p_groups text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_tpl public.workspace_templates;
  v_compat jsonb;
  v_selected text[];
  v_table_entities text[];
  v_snapshot jsonb;
  v_before jsonb;
  v_change_set jsonb;
  v_plan_result jsonb := null;
  v_tables jsonb := '{}'::jsonb;
  v_ws jsonb := '{}'::jsonb;
  v_entity jsonb;
  v_key text;
  v_imported jsonb;
  v_applied uuid;
  v_answer jsonb;
  v_language text;
begin
  if auth.uid() is null
     or not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only someone who configures this workspace applies a template' using errcode = 'DKN01';
  end if;
  if not public.workspace_template_readable(p_template_id) then
    raise exception 'unknown template' using errcode = 'DKN02', detail = 'template';
  end if;
  select * into v_tpl from public.workspace_template_read(p_template_id, p_workspace_id);
  -- read before anything is written: the configuration may set the language of the business
  v_language := case when v_tpl.words <> '{}'::jsonb then public.workspace_template_language(v_tpl, p_workspace_id) end;

  v_compat := public.template_compatibility(v_tpl, p_groups);
  if v_compat->>'status' = 'not_supported' then
    if v_compat->>'code' = 'empty' then
      raise exception '%', v_compat->>'reason' using errcode = 'DKN02', detail = 'template';
    end if;
    raise exception 'not supported: %', v_compat->>'reason' using errcode = 'DKN02', detail = 'template';
  end if;
  v_selected := array(select jsonb_array_elements_text(v_compat->'selected'));
  v_snapshot := public.template_snapshot(v_tpl, p_workspace_id);

  -- What the target held, and what this application changes. Reading them
  -- asks exportData; a delegate who may configure but not export still
  -- applies, and the record says the snapshot was not theirs to take.
  begin
    v_before := public.export_entities(p_workspace_id, v_selected);
    v_change_set := public.configuration_group_states(
      public.configuration_change_set(p_workspace_id, v_snapshot, v_selected, 'merge'));
  exception when others then
    v_before := jsonb_build_object('unavailable', sqlerrm);
    v_change_set := null;
  end;

  v_table_entities := array(select k from unnest(v_selected) k where k <> 'floor_plan');
  if cardinality(v_table_entities) > 0 then
    for v_entity in select value from jsonb_array_elements(public.deployable_entities()) loop
      if not (v_entity->>'key') = any (v_table_entities) then continue; end if;
      for v_key in select jsonb_array_elements_text(v_entity->'workspace_keys') loop
        if (v_snapshot->'workspace') ? v_key then
          v_ws := v_ws || jsonb_build_object(v_key, v_snapshot->'workspace'->v_key);
        end if;
      end loop;
      for v_key in select jsonb_array_elements_text(v_entity->'tables') loop
        if (v_snapshot->'tables') ? v_key then
          v_tables := v_tables || jsonb_build_object(v_key, v_snapshot->'tables'->v_key);
        end if;
      end loop;
    end loop;
    -- #4028: the template's prices and rates are its owner business's
    perform set_config('deskilo.choice_source', jsonb_build_object('source', 'saved_configuration', 'key', v_tpl.key,
      'name', v_tpl.name, 'version', v_tpl.template_version)::text, true);
    v_imported := public.import_workspace_configuration(p_workspace_id,
      jsonb_build_object('workspace', v_ws || coalesce(
        (select jsonb_build_object('currency_code', o.currency_code, 'country_code', o.country_code)
           from public.workspaces o where o.id = v_tpl.owner_workspace_id),
        -- one that belongs to nobody says in which region it is right
        case when v_tpl.owner_workspace_id is null then jsonb_strip_nulls(jsonb_build_object(
          'currency_code', v_tpl.regional->>'currency_code', 'country_code', v_tpl.regional->>'country_code')) end, '{}'::jsonb),
        'tables', v_tables, 'holidays_here', v_snapshot->'holidays_here', 'plan_follows', 'floor_plan' = any (v_selected)), 'merge');
    perform set_config('deskilo.choice_source', '', true);
  end if;

  if 'floor_plan' = any (v_selected) then
    v_plan_result := public.merge_floor_plan(p_workspace_id,
        public.template_priced_plan(v_tpl, p_workspace_id, v_snapshot->'tables'->'floor_plan'))
      || public.template_price_outcome(v_tpl, p_workspace_id);
    -- what names a place of the plan, now that the plan stands
    v_imported := coalesce(v_imported, '{}'::jsonb) || jsonb_build_object('refused', coalesce(v_imported->'refused', '[]'::jsonb)
      || public.configuration_lists_import(p_workspace_id, v_tables, 'merge', true));
  end if;

  insert into public.workspace_template_applications
    (workspace_id, template_id, template_key, template_version, schema_version,
     groups, entities, change_set, before, applied_by, language)
  values
    (p_workspace_id, v_tpl.id, v_tpl.key, v_tpl.template_version, v_tpl.schema_version,
     coalesce(p_groups, '{}'), v_selected, v_change_set, v_before, auth.uid(), v_language)
  returning id into v_applied;

  v_answer := coalesce(v_plan_result, '{}'::jsonb)
         || jsonb_build_object('applied_entities', to_jsonb(v_selected),
                               'compatibility', v_compat->>'status',
                               'validation_blocked', public.template_blocked_validations(v_snapshot->'tables', v_selected),
                               'refused', case when 'closure_days' = any (v_selected) then v_snapshot->'refused' else '[]'::jsonb end
                                 || coalesce(v_imported->'refused', '[]'::jsonb),
                               'reason', v_compat->'reason');
  -- kept with the application: a business created from a configuration is told only its id
  update public.workspace_template_applications set result = v_answer where id = v_applied;
  return v_answer;
end $function$
