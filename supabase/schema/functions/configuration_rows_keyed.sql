-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_rows_keyed(p_rows jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_rows) = 'array' and jsonb_array_length(p_rows) > 0
    then not exists (select 1 from jsonb_array_elements(p_rows) e where coalesce(e.value->>'row_key', '') !~ '^r[0-9a-f]{32}$')
    else false end;
$function$
