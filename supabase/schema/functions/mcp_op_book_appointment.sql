-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_book_appointment(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessionAppointments') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.appointment_book_core(c.workspace_id, c.request_id,
      public.mcp_uuid_arg(p_args, 'service_id'), public.mcp_uuid_arg(p_args, 'practitioner_id', false),
      public.mcp_time_arg(p_args, 'starts_at'), c.member_id));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    if v_refused #>> '{data,reason}' = 'taken' then
      v_refused := jsonb_set(v_refused, '{data,next}', coalesce(v_detail::jsonb -> 'next', '[]'::jsonb));
    elsif v_refused #>> '{data,reason}' = 'not_bookable' then
      v_refused := jsonb_set(v_refused, '{data,services}', (
        select coalesce(jsonb_agg(jsonb_build_object('service_id', s.id, 'service', s.name,
                                                     'duration_minutes', s.duration_minutes) order by s.name, s.id), '[]'::jsonb)
          from public.services s
         where s.workspace_id = c.workspace_id and s.offered_as = 'appointment' and s.active
           and s.duration_minutes is not null));
    end if;
    return v_refused;
  end;
end;
$function$
