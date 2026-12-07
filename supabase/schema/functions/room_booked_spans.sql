-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.room_booked_spans(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(room_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageServices') then
    raise exception 'when a room''s place is booked is read by whoever manages the services' using errcode = 'DKN01',
          detail = 'not_allowed';
  end if;
  if p_to <= p_from or p_to - p_from > make_interval(days => 62) then
    raise exception 'a window of at most 62 days' using errcode = 'DKN01', detail = 'window';
  end if;
  return query
    select rm.id, r.starts_at, r.ends_at
      from public.session_rooms rm
      join public.reservations r on r.workspace_id = rm.workspace_id
     where rm.workspace_id = p_workspace_id and rm.place_id is not null and rm.retired_at is null
       and r.status in ('reserved', 'checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_from, p_to)
       and public.places_meet(case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                                   when r.office_id is not null then 'office' else 'level' end,
                              coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id), rm.place_kind, rm.place_id)
     order by rm.id, r.starts_at;
end;
$function$
