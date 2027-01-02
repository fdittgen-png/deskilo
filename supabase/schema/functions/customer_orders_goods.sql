-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_orders_goods(p_workspace_id uuid, p_order_ids uuid[])
 RETURNS TABLE(order_id uuid, goods_left boolean, late boolean, state text, delivered numeric, ordered numeric, still numeric, counts_lines boolean)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with known as materialized (
    -- worked out once, not for each order
    select public.workspace_today(p_workspace_id) as today, public.feature_effective(p_workspace_id, 'goodsDelivery') is true as delivers
  ), asked as materialized (
    select o.id, o.origin_quote_id, i.invoice_id
      from public.customer_orders o
      left join public.customer_order_invoicings i on i.order_id = o.id and i.workspace_id = o.workspace_id
     where o.workspace_id = p_workspace_id and o.id = any (p_order_ids) and o.order_type <> 'return' and o.status in ('confirmed', 'invoiced')
  ), line as materialized (
    select a.id as order_id, a.invoice_id, e ->> 'line_id' as line_id, (e ->> 'quantity')::numeric as ordered,
           concat_ws(chr(31), coalesce(e #>> '{unit,code}', ''), coalesce(e #>> '{unit,label}', '')) as unit,
           r.requested_on, e ->> 'requested_on' as own_day
      from asked a
      join public.customer_order_revisions r on r.order_id = a.id and r.status = 'confirmed' and r.superseded_at is null
     cross join lateral jsonb_array_elements(r.lines) e
     where e ->> 'supply' = 'goods'
  ), chain as (
    -- a delivery is made from the order, the quote it came from or the invoice it became
    select a.id as order_id, 'order' as kind, a.id from asked a
    union all select a.id, 'quote', a.origin_quote_id from asked a where a.origin_quote_id is not null
    union all select a.id, 'invoice', a.invoice_id from asked a where a.invoice_id is not null
  ), sent as materialized (
    select c.order_id, gl.line_id::text as line_id,
           -- only a line of which something came back can have pieces that go again
           sum(gl.quantity - case when exists (
             select 1 from public.goods_delivery_movements gm
               join public.stock_reversals r on r.workspace_id = gm.workspace_id and r.source_movement_id = gm.movement_id
              where gm.workspace_id = gl.workspace_id and gm.delivery_line_id = gl.id)
           then public.goods_delivery_line_again(gl) else 0 end) as delivered
      from chain c
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.source_kind = c.kind and d.source_id = c.id
      join public.goods_delivery_lines gl on gl.workspace_id = d.workspace_id and gl.delivery_id = d.id
     group by c.order_id, gl.line_id
  ), credited as materialized (
    -- asked one by one, and only of the orders whose invoice has a credit note that stands
    select a.id as order_id, c.line_id, c.quantity
      from asked a cross join lateral public.goods_credited_ahead(p_workspace_id, 'order', a.id) c
     where exists (select 1 from public.invoices n
                    where n.workspace_id = p_workspace_id and n.credit_of_invoice_id = a.invoice_id and n.voided_at is null)
  ), sold as materialized (
    -- goods that left with the invoice, by no delivery
    select distinct x.invoice_id, x.invoice_line_id::text as line_id
      from asked a
      join public.stock_movements x on x.workspace_id = p_workspace_id and x.invoice_id = a.invoice_id
     where x.reason = 'sale' and x.invoice_line_id is not null
       and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)
  ), worked as (
    select l.order_id, l.ordered, l.unit, coalesce(s.delivered, 0) as delivered, coalesce(c.quantity, 0) as credited,
           case when (l.invoice_id, l.line_id) in (select w.invoice_id, w.line_id from sold w) then 0 else greatest(l.ordered - coalesce(s.delivered, 0) - coalesce(c.quantity, 0), 0) end as still,
           coalesce(whole.ship_confirmed_on, own.ship_confirmed_on, l.requested_on, public.document_day(l.own_day)) as due
      from line l
      left join sent s on s.order_id = l.order_id and s.line_id = l.line_id
      left join credited c on c.order_id = l.order_id and c.line_id = l.line_id
      left join public.customer_order_ship_dates whole on whole.order_id = l.order_id and whole.line_id = ''
      left join public.customer_order_ship_dates own on own.order_id = l.order_id and own.line_id = l.line_id
  ), counted as (
    select w.order_id, bool_or(w.still > 0) as goods_left,
           coalesce(bool_or(w.ordered > w.delivered + w.credited and w.due < (select k.today from known k)), false) as late,
           case when bool_and(w.still = 0) then 'complete'
                when bool_and(greatest(w.delivered, w.ordered - w.still - w.credited) = 0) then 'none' else 'partial' end as state,
           -- goods that left with the invoice are no delivery, so what is not left counts as delivered too
           sum(greatest(w.delivered, w.ordered - w.still - w.credited)) as delivered, sum(w.ordered) as ordered, sum(w.still) as still,
           -- goods in different units are never added up: their lines are counted
           count(distinct w.unit) > 1 as counts_lines,
           count(*) as lines, count(*) filter (where w.still = 0) as lines_done
      from worked w
     group by w.order_id
  )
  -- nothing is said of deliveries where goods leave on none
  select c.order_id, c.goods_left, c.late, case when f.delivers then c.state end,
         case when f.delivers then case when c.counts_lines then c.lines_done else c.delivered end end,
         case when f.delivers then case when c.counts_lines then c.lines else c.ordered end end,
         case when f.delivers then case when c.counts_lines then c.lines - c.lines_done else c.still end end,
         case when f.delivers then c.counts_lines end
    from counted c cross join known f
$function$
