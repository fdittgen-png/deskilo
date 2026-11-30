-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.readiness_section_revision(p_section jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select md5(coalesce(p_section->>'state', '') || coalesce(p_section->>'reason', '')
             || coalesce(p_section->>'count', ''));
$function$
