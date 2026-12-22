-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_op_reserve_room(c mcp_call_context, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_room public.session_rooms;
  v_done jsonb;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessionRoomReservations') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not (public.has_permission(c.workspace_id, 'reserveRooms') or public.has_permission(c.workspace_id, 'manageServices')) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  v_room := public.mcp_room_asked(c.workspace_id, p_args);
  if v_room.id is null then
    return public.mcp_outcome('not_found', null, 'not_found');
  end if;
  begin
    v_done := public.session_room_reserve_core(c.workspace_id, c.request_id, v_room.id, p_args ->> 'purpose',
      public.mcp_time_arg(p_args, 'starts_at'), public.mcp_time_arg(p_args, 'ends_at'), null, p_args ->> 'note', 0, 0);
  exception when sqlstate 'DKO17' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    -- the reason with the values the person needs to choose another time
    return jsonb_set(public.mcp_session_refused(v_state, v_detail), '{data}',
      (public.mcp_session_refused(v_state, v_detail) -> 'data')
      || case when v_state = 'DKO17' then coalesce(nullif(v_detail, ''), '{}')::jsonb else '{}'::jsonb end);
  end;
  return public.mcp_outcome(case when (v_done ->> 'pending')::boolean then 'pending_validation' else 'completed' end,
                            v_done || jsonb_build_object('room', v_room.name));
end;
$function$
