-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_linked_servers()
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(x order by x), '{}')
    from unnest(string_to_array(public.setting_value(null, 'instance.linked_servers') #>> '{}', ' ')) x where x <> ''
$function$
