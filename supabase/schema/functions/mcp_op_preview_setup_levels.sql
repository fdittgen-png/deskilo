-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_preview_setup_levels(c mcp_call_context, p_args jsonb)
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
  return public.mcp_outcome('completed', jsonb_build_object('changes', v->'changes',
    'switch_on', v->'switch_on', 'switch_off', v->'switch_off', 'gaps', v->'gaps',
    'ready_to_apply', v->'ready_to_apply'));
end;
$function$
