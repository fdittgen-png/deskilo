-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_scope_on_hand(p_workspace_id uuid, p_item_id uuid, p_variant_id uuid, p_lot_id uuid, p_location_id uuid)
 RETURNS numeric
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(b.quantity), 0)::numeric(18, 6) from public.stock_balances b
   where b.workspace_id = p_workspace_id and b.item_id = p_item_id
     and b.variant_id is not distinct from p_variant_id
     and (b.lot_id is not distinct from p_lot_id
          or (p_lot_id is null and exists (select 1 from public.services s where s.id = p_item_id and s.tracking = 'none')))
     and b.location_id = p_location_id
$function$
