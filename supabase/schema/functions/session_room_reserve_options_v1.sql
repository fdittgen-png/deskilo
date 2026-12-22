-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reserve_options_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessionRoomReservations')
     or not (v_any or public.has_permission(p_workspace_id, 'reserveRooms')) then
    perform public.refuse('DKN01', null, 'not allowed to reserve a room');
  end if;
  return jsonb_build_object(
    'for_anyone', v_any,
    'practitioner_id', (select p.id from public.session_practitioners p
                         where p.workspace_id = p_workspace_id and p.member_id = v_me and p.retired_at is null),
    'rooms', coalesce((select jsonb_agg(jsonb_build_object('room_id', r.id, 'name', r.name, 'kind', r.kind,
                                'capacity', r.capacity, 'rules', public.session_room_reserve_rules(p_workspace_id, r.id))
                                order by lower(r.name), r.id)
                         from public.session_rooms r
                        where r.workspace_id = p_workspace_id and r.retired_at is null), '[]'::jsonb));
end;
$function$
