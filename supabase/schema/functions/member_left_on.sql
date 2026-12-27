-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_left_on(p_member uuid)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select max(c.applied_on) from public.member_term_changes c
   where c.member_id = p_member and c.kind = 'status' and c.state = 'applied'
     and c.to_status = 'exited' and c.from_status in ('active', 'paused')
$function$
