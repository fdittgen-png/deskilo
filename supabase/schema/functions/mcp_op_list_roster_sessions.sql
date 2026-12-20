-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_roster_sessions(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_from timestamptz := public.mcp_time_arg(p_args, 'from');
  v_to timestamptz := public.mcp_time_arg(p_args, 'to');
  v_mine boolean := coalesce((p_args ->> 'mine')::boolean, true);
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'viewRoster') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', jsonb_build_object('items',
      public.session_my_day_core(c.workspace_id, v_from, v_to, v_mine)));
  exception when sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$function$
