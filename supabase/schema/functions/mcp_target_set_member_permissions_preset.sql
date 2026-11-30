-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_set_member_permissions_preset(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v jsonb;
begin
  perform public.mcp_setup_target_guard(p_workspace_id, p_args, array['workspace_id', 'request_id', 'preset']);
  v := public.setup_member_rights_plan(p_workspace_id, p_args);
  return jsonb_build_object('kind', 'member_rights', 'changes', v->'changes', 'revision', v->>'revision');
end;
$function$
