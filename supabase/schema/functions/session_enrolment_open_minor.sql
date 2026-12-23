-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_enrolment_open_minor(p_enrolment_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select e.price_minor from public.session_enrolments e
   where e.id = p_enrolment_id and e.price_minor > 0 and (e.state = 'active' or e.price_kept)
     and public.session_enrolment_paid_by(e.id) is null;
$function$
