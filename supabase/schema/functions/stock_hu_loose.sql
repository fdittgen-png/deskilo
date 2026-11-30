-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_hu_loose(p_workspace_id uuid, p_item uuid, p_variant uuid, p_lot uuid, p_location uuid, p_except uuid DEFAULT NULL::uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select sum(b.quantity) from public.stock_balances b
                    where b.workspace_id = p_workspace_id and b.item_id = p_item and b.variant_id is not distinct from p_variant
                      and b.lot_id is not distinct from p_lot and b.location_id = p_location), 0)
       - coalesce((select sum(l.quantity) from public.stock_handling_unit_lines l
                     join public.stock_handling_units u on u.workspace_id = l.workspace_id and u.id = l.unit_id
                    where l.workspace_id = p_workspace_id and l.item_id = p_item and l.variant_id is not distinct from p_variant
                      and l.lot_id is not distinct from p_lot and u.location_id = p_location and u.state = 'open'
                      and u.id is distinct from p_except), 0)
$function$
