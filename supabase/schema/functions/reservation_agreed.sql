-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_agreed(p_reservation uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.reservations r where r.id = p_reservation and r.rented)
      or exists (select 1 from public.reservation_charges c where c.reservation_id = p_reservation and c.reversed_at is null)
      or exists (select 1 from public.member_credit_uses u where u.reservation_id = p_reservation and u.released_at is null)
      or exists (select 1 from public.session_entitlement_uses u where u.reservation_id = p_reservation)
      or exists (select 1 from public.project_entries p where p.reservation = p_reservation)
$function$
