-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_create_invitations(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_refusal jsonb := public.mcp_setup_refusal(c.workspace_id, p_args, array['workspace_id', 'request_id',
    'first_name', 'last_name']);
  v jsonb;
  v_code text;
  v_id uuid;
begin
  if v_refusal is not null then return v_refusal; end if;
  if not public.has_permission(c.workspace_id, 'manageMembers') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v := public.setup_invitation_plan(c.workspace_id, p_args);
  v_code := public.create_invitation(c.workspace_id, false, v->>'first_name', v->>'last_name', null, false);
  select i.id into v_id from public.invitations i where i.workspace_id = c.workspace_id and i.code = v_code;
  return public.mcp_outcome('completed', jsonb_build_object('invitation_id', v_id, 'status', 'open'));
end;
$function$
