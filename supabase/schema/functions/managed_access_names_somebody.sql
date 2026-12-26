-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.managed_access_names_somebody(p_access jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_access->'roles', 'null'::jsonb) <> 'null'::jsonb
      or coalesce(p_access->'members', 'null'::jsonb) not in ('null'::jsonb, '[]'::jsonb);
$function$
