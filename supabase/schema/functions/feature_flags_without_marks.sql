-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.feature_flags_without_marks(p_flags jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when p_flags is null or jsonb_typeof(p_flags) <> 'object' then p_flags
              else (select coalesce(jsonb_object_agg(e.key, e.value) filter (where e.key !~ 'WithoutNeeds$'), '{}'::jsonb)
                      from jsonb_each(p_flags) e) end
$function$
