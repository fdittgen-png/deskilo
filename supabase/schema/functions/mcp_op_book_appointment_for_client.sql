-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_book_appointment_for_client(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_service uuid := public.mcp_uuid_arg(p_args, 'service_id');
  v_practitioner uuid := public.mcp_uuid_arg(p_args, 'practitioner_id', false);
  v_starts timestamptz := public.mcp_time_arg(p_args, 'starts_at');
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessionAppointments') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.session_books_for_anyone(c.workspace_id)
     and not public.has_permission(c.workspace_id, 'bookOwnAppointments') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.mcp_session_named(
      public.appointment_book_for_client_core(c.workspace_id, c.request_id, v_service, v_practitioner, v_starts,
                                              jsonb_build_object('member_id', v_member)), 'client'));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    if v_refused #>> '{data,reason}' = 'taken' then
      v_refused := jsonb_set(v_refused, '{data,next}', coalesce(v_detail::jsonb -> 'next', '[]'::jsonb));
    end if;
    return v_refused;
  end;
end;
$function$
