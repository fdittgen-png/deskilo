-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_delivery(o customer_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with lines as (
    select x.pos, g.line_id, (x.e ->> 'quantity')::numeric as ordered, g.quantity_left as still,
           -- goods that left with the invoice are no delivery, so what is not left counts as delivered too
           greatest(coalesce(d.delivered, 0), (x.e ->> 'quantity')::numeric - g.quantity_left - coalesce(a.quantity, 0)) as delivered,
           coalesce(a.quantity, 0) as credited,
           p.allowed, p.source, not p.allowed and not whole.allowed as together
      from public.customer_order_revisions r
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', null) whole
     cross join lateral jsonb_array_elements(r.lines) with ordinality x (e, pos)
      join public.order_goods_left(o.id) g on g.line_id = x.e ->> 'line_id'
      left join public.goods_delivered(o.workspace_id, 'order', o.id) d on d.line_id::text = g.line_id
      left join public.goods_credited_ahead(o.workspace_id, 'order', o.id) a on a.line_id = g.line_id
     cross join lateral public.sales_policy_effective(o.workspace_id, 'partial_delivery', o.subject_member_id,
                                                      r.header -> 'policies', x.e -> 'policies') p
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and o.order_type <> 'return' and o.status in ('confirmed', 'invoiced')
       and public.feature_effective(o.workspace_id, 'goodsDelivery') is true
  )
  select case when count(*) > 0 then jsonb_build_object(
           'state', case when bool_and(l.still = 0) then 'complete'
                         when bool_and(l.delivered = 0) then 'none' else 'partial' end,
           'lines', jsonb_agg(jsonb_build_object(
             'line_id', l.line_id, 'ordered', trim_scale(l.ordered)::text, 'delivered', trim_scale(l.delivered)::text,
             'left', trim_scale(l.still)::text, 'credited', trim_scale(l.credited)::text, 'allowed', l.allowed, 'source', l.source, 'together', l.together)
             order by l.pos)) end
    from lines l;
$function$
