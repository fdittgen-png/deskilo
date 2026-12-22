-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_taken(p_workspace_id uuid, p_room_id uuid, p_span tstzrange, p_except uuid DEFAULT NULL::uuid)
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if exists (select 1 from public.sessions o
              where o.workspace_id = p_workspace_id and o.room_id = p_room_id
                and o.id is distinct from p_except
                and public.session_state_occupies(o.state) and o.occupied && p_span) then
    return true;
  end if;
  -- a shared room: a booking of its place, or of a place above or below it, takes it too
  return exists (select 1 from public.session_rooms r
                   join public.reservations b on b.workspace_id = r.workspace_id
                  where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
                    and b.status in ('reserved', 'checked_in')
                    and tstzrange(b.starts_at, b.ends_at) && p_span
                    and public.places_meet(
                          case when b.seat_id is not null then 'seat'
                               when b.desk_id is not null then 'desk'
                               when b.office_id is not null then 'office' else 'level' end,
                          coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id),
                          r.place_kind, r.place_id));
end;
$function$
