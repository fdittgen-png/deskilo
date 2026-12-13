-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_publish_list(p_ids uuid[])
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(jsonb_agg(jsonb_build_object('session_id', k.id, 'starts_at', k.starts_at, 'service_id', k.service_id)
                            order by k.starts_at, k.id), '[]')
    from public.sessions k where k.id = any(p_ids)
$function$
