-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_request_to_join_session(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessions')
     or not public.feature_effective(c.workspace_id, 'sessionRequests') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- the contract names no member; a caller that names another person is refused, not answered with the person's own request
  if p_args ->> 'member_id' <> c.member_id::text then
    return public.mcp_session_refused('DKO08', '{"reason": "not_allowed"}');
  end if;
  begin
    return public.mcp_outcome('completed', public.session_join_request_send_core(c.workspace_id, c.request_id, v_session,
      null, c.member_id, p_args ->> 'message'));
  exception when sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    -- the app says how long before the start requests close, so the assistant can say it too
    if v_refused #>> '{data,reason}' = 'requests_closed' then
      v_refused := jsonb_set(v_refused, '{data,hours}', v_detail::jsonb -> 'hours');
    end if;
    return v_refused;
  end;
end;
$function$
