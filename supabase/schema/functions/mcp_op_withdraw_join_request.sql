-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_withdraw_join_request(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_join_request uuid;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions')
     or not public.feature_effective(c.workspace_id, 'sessionRequests') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- the connected person's own request only: another person's is not found, as in the app
  select r.id into v_join_request from public.session_join_requests r
   where r.workspace_id = c.workspace_id and r.session_id = v_session and r.member_id = c.member_id
   order by r.state = 'requested' desc, r.created_datetime desc, r.id limit 1;
  if v_join_request is null or p_args ->> 'member_id' <> c.member_id::text then
    return public.mcp_session_refused('DKO09', '{"reason": "unknown"}');
  end if;
  begin
    return public.mcp_outcome('completed',
      public.session_join_request_withdraw_core(c.workspace_id, c.request_id, v_join_request, c.member_id));
  exception when sqlstate 'DKO09' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$function$
