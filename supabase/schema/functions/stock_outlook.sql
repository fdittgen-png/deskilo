-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_outlook(p_workspace_id uuid)
 RETURNS TABLE(item_id uuid, on_order numeric, in_drafts numeric, promised numeric, unread integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with open_line as (
    select l.service_id as item_id, nullif(btrim(l.unit), '') as unit,
           l.quantity - l.received_quantity - l.rejected_quantity + l.replaced_quantity as quantity,
           case when o.state = 'draft' then 'draft' else 'order' end as kind
      from public.purchase_orders o
      join public.purchase_order_lines l on l.order_id = o.id
     where o.workspace_id = p_workspace_id and o.state in ('draft', 'sent', 'partly_received')
       and o.closed_at is null
       and l.service_id is not null
    union all
    select g.item_id, g.unit, g.quantity_left, 'promise'
      from public.customer_orders o
     cross join lateral public.order_goods_left(o.id) g
     where o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced') and o.order_type <> 'return'
       and g.item_id is not null
  ), counted as (
    -- six decimals, as the stock ledger keeps a quantity
    select s.id as item_id, w.kind, f.num is null as unknown,
           trim_scale(round(w.quantity * f.num / f.den, 6)) as quantity
      from open_line w
      join public.services s on s.id = w.item_id and s.workspace_id = p_workspace_id
      left join lateral public.unit_factor(p_workspace_id, s.id, w.unit, s.inventory_unit) f on true
     where w.quantity > 0
  )
  select c.item_id,
         coalesce(sum(c.quantity) filter (where c.kind = 'order'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'draft'), 0),
         coalesce(sum(c.quantity) filter (where c.kind = 'promise'), 0),
         (count(*) filter (where c.unknown))::integer
    from counted c
   group by c.item_id;
$function$
