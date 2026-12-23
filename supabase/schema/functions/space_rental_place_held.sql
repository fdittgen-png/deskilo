-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_place_held(p_workspace_id uuid, p_kind text, p_place_id uuid, p_span tstzrange)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.reservations r
     where r.workspace_id = p_workspace_id and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && p_span
       and public.places_meet(p_kind, p_place_id,
             case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                  when r.office_id is not null then 'office' else 'level' end,
             coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id)))
  or exists (
    select 1 from public.sessions s join public.session_rooms rm on rm.id = s.room_id
     where s.workspace_id = p_workspace_id and public.session_state_occupies(s.state) and rm.place_id is not null
       and s.occupied && p_span and public.places_meet(p_kind, p_place_id, rm.place_kind, rm.place_id))
  or exists (
    select 1 from public.session_room_reservations x
      join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
     where x.workspace_id = p_workspace_id and x.state in ('requested', 'reserved') and rm.place_id is not null
       and x.occupied && p_span and public.places_meet(p_kind, p_place_id, rm.place_kind, rm.place_id))
$function$
