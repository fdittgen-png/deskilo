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
  begin
    perform public.set_feature_flags(c.workspace_id, v->'flags', v->'expected');
  exception when sqlstate 'DK409' then
    return public.mcp_outcome('conflict', null, 'confirmation_stale');
  end;
  return public.mcp_outcome('completed', jsonb_build_object('changes', v->'changes',
    'switch_on', v->'switch_on', 'switch_off', v->'switch_off',
    'levels', public.setup_current_levels(
      (select coalesce(feature_flags, '{}'::jsonb) from public.workspaces where id = c.workspace_id),
      (select country_code from public.workspaces where id = c.workspace_id))));
end;
$function$
