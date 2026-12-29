-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_moved_answer(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce((select jsonb_build_object('outcome', 'moved', 'answer', jsonb_build_object('address', d.to_address))
                     from public.business_departures d
                    where public.business_moved_away(p_workspace_id) and d.business_id = any (public.business_rest_rooms(p_workspace_id))
                      and d.released_at is not null and d.ended_at is null), '{"outcome": "at_rest"}')
$function$
