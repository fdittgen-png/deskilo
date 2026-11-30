-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.imported_branding(p_current jsonb, p_incoming jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when p_mode = 'merge'
              then coalesce(p_current, '{}'::jsonb) || public.branding_clean(p_incoming, false)
              else public.branding_clean(p_incoming, false) end;
$function$
