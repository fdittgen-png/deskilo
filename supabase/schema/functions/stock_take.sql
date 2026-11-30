-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_take(p_workspace_id uuid, p_item_id uuid, p_location_id uuid, p_quantity numeric, p_variant_id uuid DEFAULT NULL::uuid)
 RETURNS TABLE(lot_id uuid, quantity numeric)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_left numeric := p_quantity;
  r record;
begin
  for r in
    select b.lot_id as lot, b.quantity as q
      from public.stock_balances b left join public.stock_lots l on l.id = b.lot_id
     where b.workspace_id = p_workspace_id and b.item_id = p_item_id
       and b.variant_id is not distinct from p_variant_id
       and b.location_id = p_location_id and b.quantity > 0
     order by (b.lot_id is not null), l.expires_on nulls last, l.created_datetime
  loop
    exit when v_left <= 0;
    lot_id := r.lot;
    quantity := least(r.q, v_left);
    v_left := v_left - quantity;
    return next;
  end loop;
  if v_left > 0 then
    lot_id := null;
    quantity := v_left;
    return next;
  end if;
end;
$function$
