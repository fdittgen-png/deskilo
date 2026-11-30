-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_set_workspace_basics(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id',
    'timezone', 'default_locale', 'address']);
  v jsonb;
  v_settings jsonb := '{}'::jsonb;
  ch jsonb;
begin
  if v_refusal is not null then return v_refusal; end if;
  if not public.has_permission(c.workspace_id, 'workspaceSettings') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v := public.setup_basics_plan(c.workspace_id, p_args);
  for ch in select e from jsonb_array_elements(v->'changes') e loop
    v_settings := v_settings || jsonb_build_object(ch->>'field', ch->'to');
  end loop;
  perform public.save_workspace_settings(c.workspace_id, null, v_settings);
  return public.mcp_outcome('completed', jsonb_build_object('changes', v->'changes'));
end;
$function$
