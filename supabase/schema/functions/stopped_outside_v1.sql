-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stopped_outside_v1(p_workspace_id uuid, p_sources text[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_object_agg(s, public.stopped_outside_of(p_workspace_id, s)), '{}'::jsonb) from unnest(p_sources) s;
$function$
