-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_same_text(p_a jsonb, p_b jsonb)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select coalesce(case when p_a #>> '{unit,code}' is not distinct from p_b #>> '{unit,code}' then left(btrim(p_a ->> 'description'), 300) = left(btrim(p_b ->> 'description'), 300)
    when p_b -> 'unit' is null then left(public.interworkspace_line_text(p_a, false), 300) = left(btrim(p_b ->> 'description'), 300)
    when p_a -> 'unit' is null then left(public.interworkspace_line_text(p_b, false), 300) = left(btrim(p_a ->> 'description'), 300) end, false);
$function$
