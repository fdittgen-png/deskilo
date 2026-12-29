-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_goods_lines(p_workspace_id uuid, p_credit_id uuid)
 RETURNS TABLE(line_id text, name text, unit text, quantity numeric, place text, may_go_again boolean, closed_order_id uuid, closed_order text)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  with note as (
    select i.credit_of_invoice_id as invoice_id, l.e as line, l.n, l.e #>> '{commercial,line_id}' as line_id, l.e #>> '{commercial,credits_line_id}' as sold_id
      from public.invoices i cross join lateral jsonb_array_elements(i.lines) with ordinality l (e, n)
     where i.id = p_credit_id and i.workspace_id = p_workspace_id and i.credit_of_invoice_id is not null
  ), back as materialized (
    select b.*, m.item_id, m.variant_id, m.to_location_id
      from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
      join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = b.movement_id
     where b.still > 0
  ), part as materialized (
    -- each item of each delivery the goods had left on: what left, what is open again already, what would be
    select b.line_id, gl.id, gl.line_id as sold_id, gl.quantity, d.source_kind, d.source_id, min(b.sale_id::text)::uuid as sale_id,
           sum(b.still) as still, g.gone, g.again
      from back b
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
      join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
     cross join lateral (
       select sum(y.quantity) as gone, sum(public.goods_movement_again(p_workspace_id, y.id)) as again
         from public.goods_delivery_movements z join public.stock_movements y on y.workspace_id = p_workspace_id and y.id = z.movement_id
        where z.workspace_id = p_workspace_id and z.delivery_line_id = gl.id and y.item_id = b.item_id and y.variant_id is not distinct from b.variant_id) g
     group by b.line_id, gl.id, gl.line_id, gl.quantity, d.source_kind, d.source_id, b.item_id, b.variant_id, g.gone, g.again
  ), opened as (
    select x.source_id, x.sold_id, sum(x.quantity) as quantity
      from (select p.source_id, p.sold_id, p.id, p.quantity * min(p.still / p.gone) as quantity from part p group by p.source_id, p.sold_id, p.id, p.quantity) x
     group by x.source_id, x.sold_id
  ), refused as (
    select b.line_id from back b
     where not exists (select 1 from public.goods_delivery_movements gm where gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id)
    union
    select p.line_id from part p join opened o on o.source_id = p.source_id and o.sold_id = p.sold_id
     where public.goods_again_closed(p_workspace_id, p.source_kind, p.source_id) is not distinct from 'cancelled'
        or public.goods_again_room(p_workspace_id, p.sale_id) < round(o.quantity * p.gone / p.quantity, 6)
        or public.goods_again_whole(p_workspace_id, p.sale_id) and (p.still + p.again <> p.gone
           or exists (select 1 from public.goods_again_credited c join public.invoices i on i.id = c.credit_invoice_id
                       where c.workspace_id = p_workspace_id and c.delivery_line_id = p.id and i.voided_at is null and i.id <> p_credit_id))
  )
  select n.line_id, coalesce(s.name, n.line ->> 'description', ''), coalesce(n.line #>> '{commercial,unit,label}', ''),
         round(coalesce(t.quantity, w.quantity) * h.share, 6), h.place,
         public.feature_effective(p_workspace_id, 'goodsDelivery') is true and not exists (select 1 from refused r where r.line_id = n.line_id),
         c.id, c.reference
    from note n
    left join public.services s on s.workspace_id = p_workspace_id and s.id = (n.line #>> '{stock,item_id}')::uuid
    -- the quantity of the line it credits, on deliveries of their own what was delivered of it, by the share that is here
   cross join lateral (
     select (l #>> '{commercial,quantity}')::numeric as quantity from public.invoices i cross join lateral jsonb_array_elements(i.lines) l
      where i.id = n.invoice_id and i.workspace_id = p_workspace_id and l #>> '{commercial,line_id}' = n.sold_id) w
   cross join lateral (
     select sum(gl.quantity) as quantity from public.goods_delivery_lines gl
      where gl.workspace_id = p_workspace_id and gl.id in (
        select gm.delivery_line_id from public.invoice_sale_movements(p_workspace_id, n.invoice_id) sm
          join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = sm.movement_id
         where sm.invoice_line_id::text = n.sold_id)) t
   cross join lateral (
     select min(k.still / k.sold) as share,
            (select string_agg(distinct coalesce(nullif(l.name, ''), l.code), ', ') from back b join public.stock_locations l on l.workspace_id = p_workspace_id and l.id = b.to_location_id
              where b.line_id = n.line_id) as place
       from (select sum(b.still) as still, (
               select sum(m.quantity) from public.invoice_sale_movements(p_workspace_id, n.invoice_id) sm
                 join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = sm.movement_id
                where sm.invoice_line_id::text = n.sold_id and m.item_id = b.item_id and m.variant_id is not distinct from b.variant_id) as sold
               from back b where b.line_id = n.line_id group by b.item_id, b.variant_id) k) h
    left join lateral (
      select o.id, o.reference from part p cross join lateral public.goods_again_documents(p_workspace_id, p.source_kind, p.source_id) x
        join public.customer_orders o on o.workspace_id = p_workspace_id and o.id = x.id and x.kind = 'order'
       where p.line_id = n.line_id and o.closed_at is not null order by o.id limit 1) c on true
   where n.line_id in (select b.line_id from back b)
   order by n.n;
$function$
