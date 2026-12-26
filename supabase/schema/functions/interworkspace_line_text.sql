-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_line_text(p_line jsonb, p_unit_known boolean)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select btrim(case when p_unit_known then p_line ->> 'description' else concat_ws(' · ', p_line ->> 'description', p_line #>> '{unit,label}') end);
$function$
