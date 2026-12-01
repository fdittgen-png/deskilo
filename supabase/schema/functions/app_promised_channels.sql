-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.app_promised_channels()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(substr(d.key, length('apps.promises_') + 1) order by d.key), '{}')
    from public.setting_definitions d
   where d.key like 'apps.promises\_%'
     and coalesce((public.setting_value(null, d.key))::text = 'true', false)
$function$
