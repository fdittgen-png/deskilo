-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.setup_sources_valid(p jsonb, p_allowed text[])
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p is not null and jsonb_typeof(p) = 'object'
     and not exists (select 1 from jsonb_each(p) s
                      where jsonb_typeof(s.value) <> 'string' or s.key !~ '^[a-z][a-z_]*$'
                         or not ((s.value #>> '{}') = any (p_allowed)));
$function$
