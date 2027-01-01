-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_lot_price_change(p_lot_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with bought as (
    select distinct z.order_id, m.item_id from public.stock_receipt_allocations m
      join public.purchase_order_lines z on z.id = m.order_line_id where m.lot_id = p_lot_id
  ), credited as (
    select sum(c.lowers_cents) / nullif(max(c.base_cents), 0) as share from bought b cross join lateral public.stock_price_credits(b.order_id, b.item_id) c
  ), goods as (
    select l.id, coalesce(l.happened_at, l.created_datetime) as happened,
           l.total_cost_minor - (select sum(c.amount_minor + c.price_minor) from public.stock_lot_vat_changes c where c.lot_id = l.id) as cost
      from public.stock_lots l
     where l.id in (select a.lot_id from bought b join public.purchase_order_lines y on y.order_id = b.order_id
                      join public.stock_receipt_allocations a on a.order_line_id = y.id and a.item_id = b.item_id)
       and exists (select 1 from public.stock_lot_vat_changes c where c.lot_id = l.id)
  ), upto as (
    select coalesce(sum(g.cost) filter (where (g.happened, g.id) < (me.happened, me.id)), 0) as before, max(me.cost) as cost
      from goods me cross join goods g where me.id = p_lot_id
  )
  select coalesce((select (round(u.before * c.share) - round((u.before + u.cost) * c.share))::bigint from upto u cross join credited c), 0);
$function$
