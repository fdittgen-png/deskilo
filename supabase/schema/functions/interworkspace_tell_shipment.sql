-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_tell_shipment(p_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  o public.interworkspace_orders;
  v_order public.purchase_orders;
  v_sale jsonb;
  v_pairs jsonb;
  v_day date;
  v_days jsonb;
  v_lines jsonb;
  v_left integer;
  d record;
begin
  select * into o from public.interworkspace_orders x where x.id = p_id;
  if o.id is null or not public.interworkspace_tells(o) or not public.interworkspace_pair_held(o.workspace_id, o.buyer_workspace_id) then return; end if;
  select * into v_order from public.purchase_orders p where p.id = o.purchase_order_id;
  if v_order.id is null or v_order.state in ('draft', 'cancelled') or v_order.closed_at is not null then return; end if;
  v_sale := public.interworkspace_shipped_lines(o);
  if v_sale is null then return; end if;
  -- the buyer's line of each line of the seller; a line in another unit is none, for its quantity would say something else
  select coalesce(jsonb_object_agg(x.sale ->> 'id', x.purchase ->> 'id'), '{}') into v_pairs
    from public.interworkspace_paired(o.line_matches, jsonb_build_object('lines', v_sale), public.interworkspace_purchase_terms(v_order)) x
   where x.sale is not null and x.purchase is not null
     and coalesce(x.sale #>> '{unit,code}' = x.purchase #>> '{unit,code}', true);

  -- a cancelled order ships nothing: its days are gone
  select max(s.ship_confirmed_on) filter (where s.line_id = ''),
         coalesce(jsonb_object_agg(v_pairs ->> s.line_id, s.ship_confirmed_on) filter (where v_pairs ? s.line_id), '{}') into v_day, v_days
    from public.customer_order_ship_dates s join public.customer_orders c on c.id = s.order_id and c.status <> 'cancelled'
   where s.order_id = o.sales_order_id and s.ship_confirmed_on is not null;
  if v_order.seller_ships_on is distinct from v_day or exists (select 1 from public.purchase_order_lines l
       where l.order_id = v_order.id and l.seller_ships_on is distinct from (v_days ->> l.id::text)::date) then
    -- the order before its lines, as a receipt takes them; one that was received whole meanwhile takes no day any more
    perform 1 from public.purchase_orders p where p.id = v_order.id and p.state in ('sent', 'partly_received') and p.closed_at is null for update;
    if found then
      update public.purchase_orders p set seller_ships_on = v_day where p.id = v_order.id and p.seller_ships_on is distinct from v_day;
      update public.purchase_order_lines l set seller_ships_on = (v_days ->> l.id::text)::date
       where l.order_id = v_order.id and l.seller_ships_on is distinct from (v_days ->> l.id::text)::date;
    end if;
  end if;

  for d in select g.*, coalesce(g.delivered_on, (g.delivered_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date) as day
      from public.goods_delivery_chain(o.workspace_id, case when o.sales_order_id is null then 'quote' else 'order' end, coalesce(o.sales_order_id, o.quote_id)) c
      join public.goods_deliveries g on g.workspace_id = o.workspace_id and g.source_kind = c.kind and g.source_id = c.id
      join public.workspaces w on w.id = g.workspace_id
     order by g.delivered_at, g.id loop
    select coalesce(jsonb_agg(jsonb_strip_nulls(jsonb_build_object('line', v_pairs ->> gl.line_id::text, 'quantity', trim_scale(gl.quantity)::text,
             'taken_back', trim_scale(nullif(public.goods_delivery_line_back(gl), 0))::text,
             'again', trim_scale(nullif(public.goods_delivery_line_again(gl), 0))::text)) order by gl.line_id) filter (where v_pairs ? gl.line_id::text), '[]'),
           count(*) filter (where not v_pairs ? gl.line_id::text) into v_lines, v_left
      from public.goods_delivery_lines gl where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id;
    insert into public.interworkspace_deliveries as t (workspace_id, order_id, delivery_id, number, delivered_on, lines, left_out, carrier_name, tracking_code)
    values (o.buyer_workspace_id, o.id, d.id, (select coalesce(max(x.number), 0) + 1 from public.interworkspace_deliveries x where x.order_id = o.id),
      d.day, v_lines, v_left, d.carrier_name, d.tracking_code)
    on conflict (order_id, delivery_id) do update set delivered_on = excluded.delivered_on, lines = excluded.lines, left_out = excluded.left_out,
      carrier_name = excluded.carrier_name, tracking_code = excluded.tracking_code
     where (t.delivered_on, t.lines, t.left_out, t.carrier_name, t.tracking_code)
       is distinct from (excluded.delivered_on, excluded.lines, excluded.left_out, excluded.carrier_name, excluded.tracking_code);
  end loop;
  perform public.interworkspace_replaced_settle(o);
end;
$function$
