-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.trace_clean(p_text text, p_max integer)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select left(btrim(regexp_replace(regexp_replace(regexp_replace(regexp_replace(
           split_part(split_part(coalesce(p_text, ''), '?', 1), '#', 1),
           '[^@[:space:]/]+@[^@[:space:]/]+', ':email', 'g'),
           '[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}', ':id', 'g'),
           '[0-9]{3,}', ':n', 'g'),
           '[^A-Za-z0-9_.:/ -]', '', 'g')), greatest(p_max, 1))
$function$
