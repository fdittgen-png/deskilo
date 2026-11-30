-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_pieces_difference(p_workspace_id uuid, p_item_id uuid, p_place uuid)
 RETURNS TABLE(variant_id uuid, lot_id uuid, ledger numeric, pieces bigint)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with b as (select x.variant_id, x.lot_id, sum(x.quantity) q from public.stock_balances x
              where x.workspace_id = p_workspace_id and x.item_id = p_item_id and x.location_id = p_place group by 1, 2),
       u as (select y.variant_id, y.lot_id, count(*) c from public.stock_tagged_units y
              where y.workspace_id = p_workspace_id and y.item_id = p_item_id and y.location_id = p_place and y.state = 'in_stock' group by 1, 2),
       k as (select b.variant_id, b.lot_id from b union select u.variant_id, u.lot_id from u)
  select k.variant_id, k.lot_id, coalesce(b.q, 0), coalesce(u.c, 0)
    from k
    left join b on b.variant_id is not distinct from k.variant_id and b.lot_id is not distinct from k.lot_id
    left join u on u.variant_id is not distinct from k.variant_id and u.lot_id is not distinct from k.lot_id
   where coalesce(b.q, 0) <> coalesce(u.c, 0);
$function$
