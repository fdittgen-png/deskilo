-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_current(p_member uuid)
 RETURNS SETOF employment_terms
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select * from (select distinct on (t.term_id) t.* from public.employment_terms t
                  where t.member_id = p_member order by t.term_id, t.revision desc) x
   where x.state = 'stated'
$function$
