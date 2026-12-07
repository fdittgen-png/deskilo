-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.directory_person_canonical(p uuid)
 RETURNS uuid
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with recursive chain(id, merged_into, depth) as (
    select d.id, d.merged_into, 0 from public.directory_people d where d.id = p
    union all
    select d.id, d.merged_into, c.depth + 1 from public.directory_people d join chain c on d.id = c.merged_into
     where c.depth < 16)
  select id from chain where merged_into is null order by depth desc limit 1;
$function$
