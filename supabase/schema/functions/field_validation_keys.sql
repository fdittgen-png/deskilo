-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.field_validation_keys()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['min_length', 'max_length', 'min', 'max',
               'min_date', 'max_date', 'named']::text[];
$function$
