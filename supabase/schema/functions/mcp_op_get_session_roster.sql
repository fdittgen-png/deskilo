-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_get_session_roster(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_roster jsonb;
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
    v_roster := public.session_roster_core(c.workspace_id, v_session);
  exception when sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
  return public.mcp_outcome('completed', v_roster || jsonb_build_object('places', (
    select coalesce(jsonb_agg(public.mcp_session_named(p, 'person') order by o), '[]'::jsonb)
      from jsonb_array_elements(v_roster -> 'places') with ordinality x(p, o))));
end;
$function$
