-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.look_made_up_address(p_address text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select lower(p_address) ~ '(@|\.)(example\.(com|net|org)|[a-z0-9-]+\.(example|test|invalid|localhost))$'
      or lower(p_address) ~ '@(example|test|invalid|localhost)$'
$function$
