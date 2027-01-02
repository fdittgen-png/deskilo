-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_open_minor(p_booking_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.session_place_owes(b.id, b.state, coalesce(b.cancelled_late and b.cancelled_side = 'person', false), false)
    from public.session_bookings b where b.id = p_booking_id;
$function$
