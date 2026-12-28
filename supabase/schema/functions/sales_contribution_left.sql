-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_contribution_left(p_workspace_id uuid, p_quote_id uuid, p_order_id uuid)
 RETURNS TABLE(line_id text, quantity numeric, known numeric, cost numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with chain (kind, id) as (
    select 'quote', p_quote_id where p_quote_id is not null
    union select 'order', p_order_id where p_order_id is not null
    union select 'invoice', c.invoice_id from public.customer_quote_conversions c
     where c.workspace_id = p_workspace_id and c.quote_id = p_quote_id
    union select 'invoice', i.invoice_id from public.customer_order_invoicings i
     where i.workspace_id = p_workspace_id and i.order_id = p_order_id
  ), moved as (
    select gl.line_id::text as line_id,
           case when a.again = 0 then m.quantity
                when m.composition_id is not null then m.quantity * (1 - a.again / gl.quantity)
                else round(m.quantity - public.goods_movement_again(m.workspace_id, m.id) * a.again * sum(m.quantity) over (partition by gl.id)
                       / (gl.quantity * nullif(sum(public.goods_movement_again(m.workspace_id, m.id)) over (partition by gl.id), 0)), 6) end as quantity,
           m.lot_id, m.composition_id, c.kind, c.id, gl.id as part, gl.quantity - a.again as sold
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
      join public.goods_delivery_movements gm on gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id
      join public.stock_movements m on m.id = gm.movement_id
     cross join lateral (select public.goods_delivery_line_again(gl) as again) a
    union all
    select m.invoice_line_id::text, m.quantity, m.lot_id, m.composition_id, c.kind, c.id, null::uuid, null::numeric
      from chain c
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.invoice_id = c.id and m.reason = 'sale'
     where c.kind = 'invoice' and m.invoice_line_id is not null
       and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = m.id)
  ), made as (
    -- a line made of others is counted as what was sold, not as the sum of its components; its cost is theirs, and is
    -- known only when each of them has one
    select m.line_id, m.kind, m.id, m.part, m.sold, bool_and(l.id is not null) as known,
           sum(m.quantity * l.total_cost_minor / l.quantity_received) as cost
      from moved m
      left join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known'
     where m.composition_id is not null
     group by m.line_id, m.kind, m.id, m.part, m.sold
  ), gone as (
    select d.line_id, q.quantity, case when d.known then q.quantity else 0 end as known, case when d.known then d.cost else 0 end as cost
      from made d
     cross join lateral (
       select public.stock_to_inventory((x #>> '{stock,item_id}')::uuid, nullif(x #>> '{commercial,unit,code}', ''),
                coalesce(d.sold, (x #>> '{commercial,quantity}')::numeric)) as quantity
         from jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, d.kind, d.id)) x
        where x #>> '{commercial,line_id}' = d.line_id limit 1) q
    union all
    select m.line_id, m.quantity, case when l.id is not null then m.quantity else 0 end,
           coalesce(m.quantity * l.total_cost_minor / l.quantity_received, 0)
      from moved m
      left join public.stock_lots l on l.id = m.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known'
     where m.composition_id is null
  )
  select g.line_id, sum(g.quantity), sum(g.known), sum(g.cost) from gone g group by g.line_id;
$function$
