-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_set_member_permissions_preset(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id', 'preset']);
  v jsonb;
  ch jsonb;
  v_answer jsonb;
  v_pending boolean := false;
begin
  if v_refusal is not null then return v_refusal; end if;
  if not public.has_permission(c.workspace_id, 'manageRoles') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v := public.setup_member_rights_plan(c.workspace_id, p_args);
  for ch in select e from jsonb_array_elements(v->'changes') e loop
    v_answer := public.request_matrix_permission(c.workspace_id, 'member', ch->>'field', true);
    if coalesce((v_answer->>'pending')::boolean, false) then v_pending := true; end if;
  end loop;
  return public.mcp_outcome(case when v_pending then 'pending_validation' else 'completed' end,
                            jsonb_build_object('changes', v->'changes'));
end;
$function$
