-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_charge_counts(p_charge reservation_charges)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.reservations r
                  where r.id = p_charge.reservation_id and r.status in ('reserved', 'checked_in', 'completed'));
$function$
