-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_add_walk_in(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'checkInSessions') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.mcp_session_named(
      public.session_walk_in_core(c.workspace_id, c.request_id, v_session, v_member, null), 'person'));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' or sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$function$
