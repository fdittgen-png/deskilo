-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservations_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_any boolean := public.has_permission(p_workspace_id, 'manageServices');
  v_named boolean := v_any or public.has_permission(p_workspace_id, 'viewRoster');
begin
  if v_me is null or public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'sessions')
     or not (v_named or public.has_permission(p_workspace_id, 'reserveRooms')
             or exists (select 1 from public.session_practitioners p where p.workspace_id = p_workspace_id and p.member_id = v_me)) then
    perform public.refuse('DKN01', null, 'not allowed to read the room reservations');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    perform public.refuse('DKO17', '{"reason": "times"}'::jsonb, 'a window of at most 62 days');
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object('reservation_id', x.id, 'room_id', x.room_id, 'room', r.name, 'state', x.state,
                                        'starts_at', x.starts_at, 'ends_at', x.ends_at, 'mine', o.mine)
             || case when v_named or o.mine then jsonb_build_object('purpose', x.purpose, 'practitioner_id', x.practitioner_id,
                                                                    'practitioner', p.display_name)
                else '{}'::jsonb end
             || case when v_any or o.mine then jsonb_build_object('note', x.note) else '{}'::jsonb end
             order by x.starts_at, r.name, x.id)
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
      left join public.session_practitioners p on p.workspace_id = x.workspace_id and p.id = x.practitioner_id
      cross join lateral (select coalesce(p.member_id = v_me, false) as mine) o
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(p_from, p_to, '[)')), '[]'::jsonb);
end;
$function$
