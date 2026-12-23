-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.booking_change_told(p_before reservations, p_actor uuid, p_known uuid[])
 RETURNS void
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  update public.events e
     set actor_member_id = p_actor,
         payload = e.payload || jsonb_build_object(
           'desk_id', r.desk_id, 'level_id', r.level_id,
           'moved_from', jsonb_build_object(
             'seat_id', p_before.seat_id, 'desk_id', p_before.desk_id, 'office_id', p_before.office_id,
             'level_id', p_before.level_id, 'starts_at', p_before.starts_at, 'ends_at', p_before.ends_at))
    from public.reservations r
   where r.id = p_before.id and e.reservation_id = r.id and e.type = 'reservation' and e.action = 'modified'
     and e.id <> all(coalesce(p_known, '{}'));
$function$
