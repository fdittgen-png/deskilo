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
      join public.order_goods_left(o.id) g on g.line_id = e ->> 'line_id' and g.quantity_left > 0
     where r.order_id = o.id and r.status = 'confirmed' and r.superseded_at is null
       and e ->> 'supply' = 'goods'
       and coalesce(
             (select s.ship_confirmed_on from public.customer_order_ship_dates s where s.order_id = o.id and s.line_id = ''),
             (select s.ship_confirmed_on from public.customer_order_ship_dates s
               where s.order_id = o.id and s.line_id = e ->> 'line_id'),
             r.requested_on,
             public.document_day(e ->> 'requested_on')) < public.workspace_today(o.workspace_id));
$function$
