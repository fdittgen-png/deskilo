-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reserve_check_v1(p_workspace_id uuid, p_purpose text, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_reservation_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_moved public.session_room_reservations;
  v_purpose text := p_purpose;
  v_span tstzrange;
  -- whom the room would be for, where that is known: the reservation's practitioner, or the caller as one
  v_who uuid;
  v_room record;
  v_waits boolean;
  v_detail text;
  v_rooms jsonb := '[]'::jsonb;
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  if p_reservation_id is not null then
    v_moved := public.session_room_reservation_of(p_workspace_id, p_reservation_id, v_me, v_any);
    v_purpose := v_moved.purpose;
  elsif v_purpose is null or v_purpose not in ('business', 'own_work', 'not_bookable')
        or (v_purpose = 'not_bookable' and not v_any) then
    perform public.refuse('DKO17', '{"reason": "purpose"}'::jsonb, 'no such purpose for this person');
  elsif not v_any and not exists (select 1 from public.session_practitioners p
                                   where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null) then
    perform public.refuse('DKO17', '{"reason": "not_own"}'::jsonb, 'a practitioner reserves a room for themselves only');
  end if;
  v_span := public.session_room_reservation_span(v_purpose, p_starts_at, p_ends_at,
                                                 coalesce(v_moved.buffer_before_minutes, 0), coalesce(v_moved.buffer_after_minutes, 0));
  v_who := coalesce(v_moved.practitioner_id, (select p.id from public.session_practitioners p
    where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null));
  for v_room in
    select r.id, r.name from public.session_rooms r
     where r.workspace_id = p_workspace_id and (r.retired_at is null or r.id = v_moved.room_id)
     order by lower(r.name), r.id
  loop
    begin
      v_waits := public.session_room_reservation_check(p_workspace_id, v_room.id, v_purpose, p_starts_at, p_ends_at, v_span, v_any)
                 -- a manager who moves a request does not decide it
                 or (v_any and coalesce(v_moved.state = 'requested', false));
      if (v_room.id, p_starts_at, p_ends_at) is distinct from (v_moved.room_id, v_moved.starts_at, v_moved.ends_at) then
        perform public.session_room_hire_terms_for(p_workspace_id, v_room.id, v_purpose, v_who, p_starts_at, p_ends_at, v_me, v_moved.id);
      end if;
      perform public.session_room_reservation_free(p_workspace_id, v_room.id, v_span, v_moved.id);
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', true, 'waits', v_waits);
    -- the room's own refusal is its answer here; any other error is one, and is raised
    exception when sqlstate 'DKO17' then
      get stacked diagnostics v_detail = pg_exception_detail;
      v_rooms := v_rooms || jsonb_build_object('room_id', v_room.id, 'name', v_room.name, 'free', false, 'refusal', v_detail::jsonb);
    end;
  end loop;
  return v_rooms;
end;
$function$
