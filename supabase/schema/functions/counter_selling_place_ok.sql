-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_selling_place_ok(p_workspace_id uuid, p_place_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.stock_locations sl
                  where sl.id = p_place_id and sl.workspace_id = p_workspace_id and sl.active
                    and sl.kind <> 'in_transit' and not public.stock_place_is_virtual(sl.id))
$function$
