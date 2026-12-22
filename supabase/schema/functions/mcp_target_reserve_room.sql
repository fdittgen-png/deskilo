-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_target_reserve_room(p_workspace_id uuid, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_room public.session_rooms;
  v_zone text;
  v_hire jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (public.has_permission(p_workspace_id, 'reserveRooms') or public.has_permission(p_workspace_id, 'manageServices')) then
    -- the confirmation reads this condition as an operation that is not offered here
    raise exception 'no room is reserved here' using errcode = 'insufficient_privilege';
  end if;
  v_room := public.mcp_room_asked(p_workspace_id, p_args);
  if v_room.id is null then
    return null;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  begin
    v_hire := public.session_room_hire_terms(p_workspace_id, v_room.id, p_args ->> 'purpose',
      (select p.id from public.session_practitioners p
        where p.workspace_id = p_workspace_id and p.member_id = public.session_caller_member(p_workspace_id) and p.retired_at is null),
      public.mcp_time_arg(p_args, 'starts_at'), public.mcp_time_arg(p_args, 'ends_at'));
  exception when sqlstate 'DKO17' then
    -- the operation itself says why the room cannot be hired
    v_hire := null;
  end;
  return jsonb_strip_nulls(jsonb_build_object('kind', 'room_reservation', 'room', v_room.name, 'purpose', p_args ->> 'purpose',
    'starts_local', to_char(public.mcp_time_arg(p_args, 'starts_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'ends_local', to_char(public.mcp_time_arg(p_args, 'ends_at') at time zone v_zone, 'YYYY-MM-DD"T"HH24:MI'),
    'note', nullif(btrim(coalesce(p_args ->> 'note', '')), ''),
    -- the person confirms what they will be invoiced; the assistant is not told
    'price_minor', v_hire -> 'amount_minor', 'currency', v_hire -> 'currency',
    -- a name given to another room since is another room, and another price is not the one confirmed
    'revision', concat_ws(' ', v_room.id, v_hire ->> 'amount_minor', v_hire ->> 'currency')));
end;
$function$
