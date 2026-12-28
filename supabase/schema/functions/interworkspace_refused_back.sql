-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_refused_back(p_order interworkspace_orders)
 RETURNS TABLE(line_id uuid, shipped numeric, refused_back numeric, refused_again numeric)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with told as (
    select l.id, (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back, coalesce((e ->> 'again')::numeric, 0) as again,
           l.rejected_quantity, l.received_quantity + l.rejected_quantity as booked,
           coalesce(sum((e ->> 'quantity')::numeric) over (partition by l.id order by d.number range unbounded preceding exclude group), 0) as earlier
      from public.interworkspace_deliveries d
     cross join lateral jsonb_array_elements(d.lines) e
      join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  )
  select t.id, sum(t.quantity - t.back), coalesce(sum(t.back) filter (where t.refused), 0), coalesce(sum(t.again) filter (where t.refused), 0)
    from (select x.*, x.earlier < x.booked and (x.back < x.quantity or x.quantity <= x.rejected_quantity) as refused from told x) t
   group by t.id;
$function$
