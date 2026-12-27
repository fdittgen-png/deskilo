-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_shipment(p_order interworkspace_orders)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with told as (
    select d.number, d.delivered_on, d.left_out, d.carrier_name, d.tracking_code, l.id, l.line_no,
           (e ->> 'quantity')::numeric as quantity, coalesce((e ->> 'taken_back')::numeric, 0) as back,
           l.rejected_quantity, l.received_quantity + l.rejected_quantity as booked,
           coalesce(sum((e ->> 'quantity')::numeric) over (partition by l.id order by d.number range unbounded preceding exclude group), 0) as earlier
      from public.interworkspace_deliveries d
      left join lateral jsonb_array_elements(d.lines) e on true
      left join public.purchase_order_lines l on l.order_id = p_order.purchase_order_id and l.id = (e ->> 'line')::uuid
     where d.order_id = p_order.id
  ), per_line as (
    select l.id, l.line_no, l.seller_ships_on, coalesce(t.shipped, 0) as shipped,
           greatest(coalesce(t.shipped, 0) - l.received_quantity - l.rejected_quantity + least(l.rejected_quantity, coalesce(t.refused_back, 0)), 0) as on_the_way,
           case when o.state in ('sent', 'partly_received') and o.closed_at is null then greatest(l.quantity - l.received_quantity - l.rejected_quantity, 0) else 0 end as open
      from public.purchase_orders o join public.purchase_order_lines l on l.order_id = o.id
      left join (select x.id, sum(x.quantity - x.back) as shipped,
                        -- goods taken back can be the refused ones only in a parcel the buyer's bookings reach, and a parcel
                        -- taken back whole only when as much was refused: else it was called back before it arrived
                        sum(x.back) filter (where x.earlier < x.booked and (x.back < x.quantity or x.quantity <= x.rejected_quantity)) as refused_back
                   from told x where x.id is not null group by x.id) t on t.id = l.id
     where o.id = p_order.purchase_order_id
  )
  select case when o.seller_ships_on is not null or exists (select 1 from told) or exists (select 1 from per_line p where p.seller_ships_on is not null) then
      jsonb_build_object('ships_on', o.seller_ships_on,
        'lines', (select jsonb_agg(jsonb_build_object('id', p.id, 'line_no', p.line_no, 'ships_on', p.seller_ships_on, 'shipped', trim_scale(p.shipped)::text,
            'on_the_way', trim_scale(p.on_the_way)::text, 'proposed', trim_scale(least(p.on_the_way, p.open))::text) order by p.line_no) from per_line p),
        'deliveries', (select coalesce(jsonb_agg(g.said order by g.number), '[]') from (
            select t.number, jsonb_build_object('number', t.number, 'delivered_on', t.delivered_on, 'carrier_name', t.carrier_name, 'tracking_code', t.tracking_code,
                'left_out', nullif(t.left_out, 0), 'taken_back', case when bool_and(t.back >= t.quantity) then true end,
                'lines', coalesce(jsonb_agg(jsonb_build_object('id', t.id, 'line_no', t.line_no, 'quantity', trim_scale(t.quantity)::text,
                  'taken_back', trim_scale(nullif(t.back, 0))::text) order by t.line_no) filter (where t.id is not null), '[]')) as said
              from told t group by t.number, t.delivered_on, t.carrier_name, t.tracking_code, t.left_out) g)) end
    from public.purchase_orders o where o.id = p_order.purchase_order_id;
$function$
