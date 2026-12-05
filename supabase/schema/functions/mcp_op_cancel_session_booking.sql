-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_cancel_session_booking(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_booking uuid := public.mcp_uuid_arg(p_args, 'booking_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  -- the person's own booking only: another person's is not found, as in the app
  if not exists (select 1 from public.session_bookings b
                  where b.workspace_id = c.workspace_id and b.id = v_booking and b.member_id = c.member_id) then
    return public.mcp_session_refused('DKO09', '{"reason": "unknown"}');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.session_cancel_core(c.workspace_id, c.request_id, v_booking));
  exception when sqlstate 'DKO09' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$function$
