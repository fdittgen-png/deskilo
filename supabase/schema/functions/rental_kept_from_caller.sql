-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rental_kept_from_caller(p_reservation reservations)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_reservation.rented
     and not public.has_permission(p_reservation.workspace_id, 'manageReservations')
     and not public.has_permission(p_reservation.workspace_id, 'manageBilling');
$function$
