-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_apply_setup_levels(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'levels', public.setup_current_levels_on(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id), public.business_country_day(c.workspace_id))));
end $function$
