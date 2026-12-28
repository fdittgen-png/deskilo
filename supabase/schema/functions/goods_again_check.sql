-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.goods_again_check(p_workspace_id uuid, p_kind text, p_lines jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  r record;
  g record;
  v_why text;
  v_orders uuid[];
begin
  for r in select distinct on (gl.id) gl as part, gl.id, d.source_kind, d.source_id
             from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
             left join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
             left join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
             left join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
            order by gl.id loop
    if r.id is null then
      raise exception 'only goods that left on a delivery are sent again' using errcode = 'DKG18', detail = 'again';
    end if;
    v_why := public.goods_again_closed(p_workspace_id, r.source_kind, r.source_id);
    if v_why is not null then
      raise exception 'nothing more is delivered on this document: its goods are not sent again, nor back with the customer' using errcode = 'DKQ16', detail = v_why;
    end if;
    if p_kind = 'customer' and public.goods_delivery_line_again(r.part) not in (0, (r.part).quantity)
       and exists (select 1 from jsonb_array_elements(public.goods_delivery_source_lines(p_workspace_id, r.source_kind, r.source_id)) x
                    where x #>> '{commercial,line_id}' = (r.part).line_id::text and jsonb_typeof(x #> '{stock,units}') = 'array') then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = (r.part).line_id::text;
    end if;
  end loop;
  if p_kind <> 'customer' then return; end if;
  -- the lines first, then who stands behind each: asked once a line, not once a delivery of the business
  with parts as materialized (
    select distinct d.source_kind, d.source_id, gl.line_id
      from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id)
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = s.movement_id
      join public.goods_delivery_lines gl on gl.workspace_id = gm.workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = gl.workspace_id and d.id = gl.delivery_id
  )
  select array_agg(distinct a.purchase_order_id) into v_orders
    from parts x cross join lateral public.goods_again_accepted(p_workspace_id, x.source_kind, x.source_id, x.line_id) a;
  perform 1 from public.purchase_orders p where p.id = any (v_orders) order by p.id for update;
  -- how much might have come back instead: what is left now and what this return took of the same goods
  for g in select s.movement_id, public.goods_again_room(p_workspace_id, s.movement_id) as room
             from public.goods_again_movements(p_workspace_id, p_kind, p_lines) s (movement_id) order by s.movement_id loop
    if g.room < 0 then
      raise exception 'the buyer accepted these goods: they are not sent again' using errcode = 'DKQ16', detail = 'accepted,' || (
        select trim_scale(greatest(g.room + sum((e ->> 'quantity')::numeric), 0))
          from public.goods_delivery_movements gm join public.stock_movements m on m.workspace_id = gm.workspace_id and m.id = gm.movement_id
          join public.goods_delivery_movements x on x.workspace_id = gm.workspace_id and x.delivery_line_id = gm.delivery_line_id
          join public.stock_movements y on y.workspace_id = x.workspace_id and y.id = x.movement_id and y.item_id = m.item_id and y.variant_id is not distinct from m.variant_id
          join jsonb_array_elements(p_lines) e on (e ->> 'source_movement_id')::uuid = y.id and e -> 'again' = 'true'::jsonb
         where gm.workspace_id = p_workspace_id and gm.movement_id = g.movement_id);
    end if;
  end loop;
end;
$function$
