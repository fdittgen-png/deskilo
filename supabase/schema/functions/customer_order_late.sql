-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_order_late(o customer_orders)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select o.order_type <> 'return' and o.status in ('confirmed', 'invoiced') and exists (
    select 1 from public.customer_order_revisions r
     cross join lateral jsonb_array_elements(r.lines) e
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and e ->> 'supply' = 'goods'
       and (e ->> 'quantity')::numeric > coalesce((
             select g.delivered from public.goods_delivered(o.workspace_id, 'order', o.id) g
              where g.line_id::text = e ->> 'line_id'), 0)
             + coalesce((select a.quantity from public.goods_credited_ahead(o.workspace_id, 'order', o.id) a
                          where a.line_id = e ->> 'line_id'), 0)
       and coalesce(
             (select s.ship_confirmed_on from public.customer_order_ship_dates s where s.order_id = o.id and s.line_id = ''),
             (select s.ship_confirmed_on from public.customer_order_ship_dates s
               where s.order_id = o.id and s.line_id = e ->> 'line_id'),
             r.requested_on,
             public.document_day(e ->> 'requested_on')) < public.workspace_today(o.workspace_id));
$function$
