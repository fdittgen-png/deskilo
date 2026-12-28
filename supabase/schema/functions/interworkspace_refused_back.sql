-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_refused_back(p_order interworkspace_orders)
 RETURNS TABLE(line_id uuid, shipped numeric, refused_back numeric, refused_again numeric, booked_back numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with told as (
    select l.id, d.number, (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back, coalesce((e ->> 'again')::numeric, 0) as again,
           l.rejected_quantity, l.received_quantity + l.rejected_quantity as booked,
           coalesce(d.created_datetime <= (select max(r.created_datetime) from public.purchase_order_receipts r
             join public.purchase_order_receipt_lines rl on rl.receipt_id = r.id where rl.order_line_id = l.id), false) as before
      from public.interworkspace_deliveries d
     cross join lateral jsonb_array_elements(d.lines) e
      join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), near as (
    select t.*, t.before or coalesce(sum(t.quantity) filter (where t.before) over (partition by t.id), 0) < t.booked as reached from told t
  ), came as (
    select n.*, n.reached and (n.back < n.quantity or sum(n.quantity) filter (where n.reached) over (partition by n.id) - n.quantity < n.booked
             or n.quantity <= n.rejected_quantity
                and coalesce(sum(n.quantity) filter (where n.reached) over (partition by n.id order by n.number rows between unbounded preceding and 1 preceding), 0) < n.booked) as arrived
      from near n
  ), counted as (
    select c.*, c.booked - coalesce(sum(c.quantity) filter (where c.arrived) over (partition by c.id order by c.number rows between unbounded preceding and 1 preceding), 0) as rest
      from came c
  )
  select c.id, sum(c.quantity - c.back), coalesce(sum(c.back) filter (where c.arrived and c.rest > 0), 0),
         greatest(coalesce(sum(c.again) filter (where c.arrived and c.rest > 0), 0),
                  coalesce(sum(c.again) filter (where c.reached), 0) - greatest(coalesce(sum(c.quantity) filter (where c.reached), 0) - min(c.booked), 0)),
         coalesce(sum(greatest(c.back - greatest(c.quantity - c.rest, 0), 0)) filter (where c.arrived and c.rest > 0), 0)
    from counted c group by c.id;
$function$
