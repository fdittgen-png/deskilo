-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_holds(p_e session_enrolments)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select p_e.state = 'active' and (p_e.price_minor is not null
    or exists (select 1 from public.session_bookings b where b.enrolment_id = p_e.id and b.state <> 'cancelled'));
$function$
