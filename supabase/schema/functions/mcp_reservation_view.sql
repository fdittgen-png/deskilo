-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_reservation_view(p_reservation_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
           'reservation_id', r.id, 'status', r.status,
           'starts_at', r.starts_at, 'ends_at', r.ends_at,
           'seat_id', r.seat_id, 'desk_id', r.desk_id,
           'office_id', r.office_id, 'level_id', r.level_id,
           'checked_in_at', r.checked_in_at, 'checked_out_at', r.checked_out_at,
           'state_digest', public.mcp_reservation_digest(r.id))
    from public.reservations r where r.id = p_reservation_id;
$function$
