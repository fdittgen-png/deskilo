-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_shared_left(p_one uuid, p_other uuid, p_rooms uuid[])
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select (p_one = any (p_rooms) or p_other = any (p_rooms))
     and not exists (select 1 from public.workspaces w where w.id in (p_one, p_other) and w.id <> all (p_rooms))
$function$
