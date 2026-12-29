-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_own_origin()
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when public.server_origin_valid(o.origin) then o.origin end
    from (select lower(substring(c.functions_url from '^(https://[^/?#@[:space:]]+)')) as origin
            from public.push_config c where c.id) o
$function$
