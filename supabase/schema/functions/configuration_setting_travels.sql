-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_setting_travels(p_key text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.setting_definitions d where d.key = p_key and 'workspace' = any (d.scopes) and d.editable and d.type <> 'text'
    and split_part(d.key, '.', 1) = any (array['booking', 'calendar', 'dunning', 'menu', 'messaging', 'project', 'quotes', 'sales', 'sessions', 'stock'])
    and d.key !~ '(_minor|_units|_unit)$');
$function$
