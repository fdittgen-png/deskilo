-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_list_my_session_bookings(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_window tstzrange := public.mcp_session_window(p_args);
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if v_window is null then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'booking_id', x.id, 'session_id', x.session_id, 'service', x.name, 'starts_at', x.starts_at,
             'ends_at', x.ends_at, 'state', x.state, 'waiting_position', x.waiting_position,
             'cancel_deadline', x.cancel_deadline) order by x.starts_at, x.id), '[]'::jsonb)
      from (select b.id, b.session_id, v.name, s.starts_at, s.ends_at, b.state, b.waiting_position, b.cancel_deadline
              from public.session_bookings b
              join public.sessions s on s.id = b.session_id
              left join public.services v on v.id = s.service_id
             where b.workspace_id = c.workspace_id and b.member_id = c.member_id
               and s.starts_at <@ v_window
             order by s.starts_at, b.id limit 100) x)));
end;
$function$
