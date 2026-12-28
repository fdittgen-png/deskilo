-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_value_changed(p_set jsonb, p_here jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when jsonb_typeof(p_set) = 'object' and jsonb_typeof(p_here) = 'object'
    then exists (select 1 from jsonb_each(p_set) e
                  where nullif(e.value, 'null'::jsonb) is distinct from nullif(p_here -> e.key, 'null'::jsonb))
    else nullif(p_set, 'null'::jsonb) is distinct from nullif(p_here, 'null'::jsonb) end;
$function$
