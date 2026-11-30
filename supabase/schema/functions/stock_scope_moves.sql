-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_scope_moves(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_lot_id uuid, p_location_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select count(*)::integer from public.stock_movements m
   where m.workspace_id = p_workspace_id and m.item_id = p_item_id
     and m.variant_id is not distinct from p_variant_id
     and (m.lot_id is not distinct from p_lot_id
          or (p_lot_id is null and exists (select 1 from public.services s where s.id = p_item_id and s.tracking = 'none')))
     and (m.from_location_id = p_location_id or m.to_location_id = p_location_id)
$function$
