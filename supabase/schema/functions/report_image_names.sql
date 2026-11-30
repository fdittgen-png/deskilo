-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.report_image_names(p_workspace_id uuid)
 RETURNS SETOF text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select regexp_replace(o.name, '^[^/]+/report/', '') from storage.objects o
   where o.bucket_id = 'floor-plans' and o.name like p_workspace_id::text || '/report/%';
$function$
