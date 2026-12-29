-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rights_beyond(p_these text[], p_those text[])
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array(select distinct x collate "C" from unnest(p_these) x where x <> all (coalesce(p_those, '{}'::text[])) order by 1);
$function$
