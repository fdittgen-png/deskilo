-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_mcp_workspace_scope(p_client_id text, p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_out jsonb;
begin
  perform public.mcp_require_native();
  if p_workspace_id is null then raise exception 'name the workspace to remove'; end if;
  v_out := public.mcp_invalidate_consent(auth.uid(), p_client_id, p_workspace_id,
                                         'workspace_consent_withdrawn', 'self');
  return v_out || jsonb_build_object('status',
    case when jsonb_array_length(v_out->'workspaces') > 0 then 'revoked' else 'unchanged' end);
end;
$function$
