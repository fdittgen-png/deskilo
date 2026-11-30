-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_sale_place_eligible(p_workspace_id uuid, p_place uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.stock_locations sl
                  where sl.id = p_place and sl.workspace_id = p_workspace_id and sl.active
                    and not public.stock_place_is_virtual(sl.id)
                    and sl.id is distinct from public.stock_transit_place(p_workspace_id));
$function$
