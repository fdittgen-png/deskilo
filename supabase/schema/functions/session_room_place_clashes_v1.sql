-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_place_clashes_v1(p_workspace_id uuid, p_room_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_place uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'manageServices') then
    perform public.refuse('DKN01', null, 'reading the room''s clashes is not allowed');
  end if;
  select r.place_kind, r.place_id into v_kind, v_place
    from public.session_rooms r where r.workspace_id = p_workspace_id and r.id = p_room_id;
  if v_place is null then return '[]'::jsonb; end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'reservation_id', r.id, 'member_id', r.member_id,
             'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'place_kind', k.kind, 'place_id', k.id,
             'place', coalesce((select x.name from public.seats x where k.kind = 'seat' and x.id = k.id),
                               (select x.name from public.desks x where k.kind = 'desk' and x.id = k.id),
                               (select x.name from public.offices x where k.kind = 'office' and x.id = k.id),
                               (select x.name from public.levels x where k.kind = 'level' and x.id = k.id), ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at,
             'session_id', h.session_id, 'class', h.name, 'class_starts_at', h.starts_at)
           order by r.starts_at, h.starts_at, r.id, h.session_id)
      from (select s.id as session_id, coalesce(sv.name, '') as name, s.starts_at, s.occupied
              from public.sessions s
              left join public.services sv on sv.id = s.service_id
             where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
            union all
            select null::uuid, '', x.starts_at, x.occupied
              from public.session_room_reservations x
             where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')) h
      join public.reservations r on r.workspace_id = p_workspace_id
      cross join lateral (
        select case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                    when r.office_id is not null then 'office' else 'level' end as kind,
               coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id) as id) k
      left join public.members m on m.id = r.member_id
     where r.status in ('reserved', 'checked_in') and tstzrange(r.starts_at, r.ends_at) && h.occupied
       and k.id is not null and public.places_meet(k.kind, k.id, v_kind, v_place)
       and public.reservation_place_visible(p_workspace_id, r.member_id, r.seat_id, r.desk_id, r.office_id, r.level_id,
                                            r.removed_place_hidden)), '[]'::jsonb);
end;
$function$
