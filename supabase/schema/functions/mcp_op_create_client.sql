-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_create_client(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_create_client(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    v_member := public.session_client_create(c.workspace_id, jsonb_build_object(
      'first_name', p_args ->> 'first_name', 'last_name', p_args ->> 'last_name'));
  exception when sqlstate 'DKO08' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
  return public.mcp_outcome('completed', jsonb_build_object('created', true, 'member_id', v_member,
    'name', (select m.managed_name from public.members m where m.id = v_member)));
end;
$function$
