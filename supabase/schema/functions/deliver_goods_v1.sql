-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.deliver_goods_v1(p_workspace_id uuid, p_source_kind text, p_source_id uuid, p_lines jsonb, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_done public.goods_deliveries;
  v_src jsonb;
  v_invoice uuid;
  v_from uuid;
  v_to uuid;
  v_code text;
  r jsonb;
  l jsonb;
  v_line_id uuid;
  v_qty numeric;
  v_left numeric;
  v_item public.services;
  v_var uuid;
  v_lot uuid;
  v_units jsonb;
  v_unit text;
  v_inv_qty numeric;
  v_base jsonb;
  v_parts jsonb;
  v_moved jsonb;
  v_fact text;
  v_short jsonb;
  v_detail text;
  v_taken numeric;
  t record;
  v_delivery uuid := gen_random_uuid();
  v_dl uuid;
  v_out jsonb := '[]'::jsonb;
  v_went jsonb;
begin
  v_actor := public.issuing_member(p_workspace_id);
  if public.feature_effective(p_workspace_id, 'goodsDelivery') is not true then
    raise exception 'goods deliveries are not switched on in this business' using errcode = 'DKJ01';
  end if;
  select * into v_done from public.goods_deliveries where workspace_id = p_workspace_id and request_id = p_request_id;
  if v_done.id is not null then
    return jsonb_build_object('delivery_id', v_done.id, 'replayed', true);
  end if;
  -- the source, locked: two deliveries of one source take turns
  if p_source_kind = 'invoice' then
    select i.lines into v_src from public.invoices i
     where i.id = p_source_id and i.workspace_id = p_workspace_id and i.issued_at is not null and i.voided_at is null
       for update;
    v_invoice := p_source_id;
    perform 1 from public.customer_orders o
     where o.workspace_id = p_workspace_id
       and o.id in (select i.order_id from public.customer_order_invoicings i
                     where i.workspace_id = p_workspace_id and i.invoice_id = p_source_id)
       for update;
  elsif p_source_kind = 'quote' then
    perform 1 from public.customer_quotes q
     where q.id = p_source_id and q.workspace_id = p_workspace_id and q.status = 'accepted'
       and not exists (select 1 from public.customer_orders o
                        where o.origin_quote_id = q.id and o.status <> 'cancelled')
       for update;
    if found then
      -- a quote's lines are stored flat (0828): read in the invoice's shape, the line id and quantity as its commercial
      -- part and the item as its stock part (a quote names no lot and no pieces)
      select jsonb_agg(jsonb_build_object(
               'supply', e ->> 'supply',
               'commercial', jsonb_build_object('line_id', e ->> 'line_id', 'quantity', e ->> 'quantity', 'unit', e -> 'unit'),
               'stock', jsonb_strip_nulls(jsonb_build_object('item_id', e ->> 'item_id', 'variant_id', e ->> 'variant_id'))))
        into v_src
        from public.customer_quote_decisions d
        join public.customer_quote_revisions rv on rv.id = d.revision_id
        cross join lateral jsonb_array_elements(rv.lines) e
       where d.quote_id = p_source_id;
    end if;
  elsif p_source_kind = 'order' then
    -- a return order is a document only: no goods leave on it
    if exists (select 1 from public.customer_orders o
                where o.id = p_source_id and o.workspace_id = p_workspace_id and o.order_type = 'return') then
      raise exception 'a return order delivers no goods' using errcode = 'DKQ11';
    end if;
    -- #4623 SO4: a confirmed or invoiced order delivers the lines of its revision in force
    perform 1 from public.customer_orders o
     where o.id = p_source_id and o.workspace_id = p_workspace_id and o.status in ('confirmed', 'invoiced')
       for update;
    if found then
      select jsonb_agg(jsonb_build_object(
               'supply', e ->> 'supply',
               'commercial', jsonb_build_object('line_id', e ->> 'line_id', 'quantity', e ->> 'quantity', 'unit', e -> 'unit'),
               'stock', jsonb_strip_nulls(jsonb_build_object('item_id', e ->> 'item_id', 'variant_id', e ->> 'variant_id'))))
        into v_src
        from public.customer_order_revisions rv
        cross join lateral jsonb_array_elements(rv.lines) e
       where rv.order_id = p_source_id and rv.status = 'confirmed' and rv.superseded_at is null;
    end if;
  end if;
  if v_src is null or jsonb_typeof(p_lines) <> 'array' or jsonb_array_length(p_lines) = 0
     or (select count(distinct e ->> 'line_id') from jsonb_array_elements(p_lines) e) <> jsonb_array_length(p_lines) then
    raise exception 'nothing to deliver from this source' using errcode = 'DKJ02';
  end if;
  select p.place_id, p.problem into v_from, v_code from public.invoice_sale_place(p_workspace_id) p;
  v_to := public.stock_place(p_workspace_id, 'customer');
  if v_from is null or v_to is null then
    raise exception 'invoice_essentials_missing' using errcode = 'DKI01', detail = 'stock_sale_place';
  end if;
  -- the items locked in id order, as the stock path does
  perform 1 from public.services s
   where s.workspace_id = p_workspace_id
     and s.id in (select (x #>> '{stock,item_id}')::uuid from jsonb_array_elements(v_src) x where x ->> 'supply' = 'goods')
   order by s.id for update;
  -- a stopped line leaves whole, and a stopped order in one delivery
  if p_source_kind = 'order' then
    perform public.order_delivery_policy_check(p_source_id, p_lines);
  end if;
  -- one delivery goes to one address, which it keeps as the document confirmed it
  v_went := public.goods_delivery_destination(p_workspace_id, p_source_kind, p_source_id, p_lines);
  insert into public.goods_deliveries (id, workspace_id, source_kind, source_id, request_id, delivered_by_member_id,
                                       delivery_mode, ship_to)
  values (v_delivery, p_workspace_id, p_source_kind, p_source_id, p_request_id, v_actor.id,
          v_went ->> 'delivery_mode', v_went -> 'ship_to');
  for r in select e from jsonb_array_elements(p_lines) e order by e ->> 'line_id' loop
    v_line_id := nullif(r ->> 'line_id', '')::uuid;
    v_qty := nullif(r ->> 'quantity', '')::numeric;
    select e into l from jsonb_array_elements(v_src) e
     where e ->> 'supply' = 'goods' and e #>> '{commercial,line_id}' = v_line_id::text;
    if l is null or v_qty is null or v_qty <= 0 then
      raise exception 'this line cannot be delivered' using errcode = 'DKJ02', detail = coalesce(r ->> 'line_id', '');
    end if;
    v_left := (l #>> '{commercial,quantity}')::numeric
      - coalesce((select g.delivered from public.goods_delivered(p_workspace_id, p_source_kind, p_source_id) g
                   where g.line_id = v_line_id), 0);
    -- an invoice issued before deliveries were on took its goods out at issue: nothing is left on it
    if exists (
         select 1 from public.stock_movements x
          where x.workspace_id = p_workspace_id and x.invoice_line_id = v_line_id
            and x.invoice_id = coalesce(v_invoice, (select i.invoice_id from public.customer_order_invoicings i
                                                     where p_source_kind = 'order' and i.workspace_id = p_workspace_id
                                                       and i.order_id = p_source_id))
            and x.reason = 'sale'
            and not exists (select 1 from public.goods_delivery_movements gm where gm.movement_id = x.id)) then
      v_left := 0;
    end if;
    if v_qty > v_left then
      raise exception 'more than is left to deliver' using errcode = 'DKJ03',
        detail = v_line_id::text || ':' || trim_scale(greatest(v_left, 0))::text;
    end if;
    select * into v_item from public.services where id = (l #>> '{stock,item_id}')::uuid and workspace_id = p_workspace_id;
    v_var := nullif(l #>> '{stock,variant_id}', '')::uuid;
    v_lot := nullif(l #>> '{stock,lot_id}', '')::uuid;
    v_units := l #> '{stock,units}';
    v_unit := nullif(l #>> '{commercial,unit,code}', '');
    if jsonb_typeof(v_units) = 'array' and v_qty <> (l #>> '{commercial,quantity}')::numeric then
      raise exception 'a line whose pieces are named is delivered whole' using errcode = 'DKJ04', detail = v_line_id::text;
    end if;
    v_base := jsonb_strip_nulls(jsonb_build_object('item_id', v_item.id, 'variant_id', v_var, 'from', v_from, 'to', v_to,
                'invoice_line_id', case when v_invoice is not null then v_line_id end));
    v_parts := '[]'::jsonb;
    begin -- the stock part of the line: a shortage is told for all this delivery asks of the item (handler below)
    if v_item.tracking = 'none' or v_lot is not null then
      v_parts := jsonb_build_array(v_base || jsonb_strip_nulls(jsonb_build_object(
        'lot_id', v_lot, 'quantity', trim_scale(v_qty)::text, 'unit', v_unit, 'units', v_units)));
    else
      v_inv_qty := public.stock_to_inventory(v_item.id, v_unit, v_qty);
      if jsonb_typeof(v_units) = 'array' then
        -- the pieces named: each part is the lot its pieces carry
        select coalesce(jsonb_agg(v_base || jsonb_build_object('lot_id', g.lot_id, 'quantity', g.n::text,
                                  'unit', v_item.inventory_unit, 'units', g.units) order by g.first), '[]'::jsonb),
               bool_or(g.lot_id is null)
          into v_parts, v_fact
          from (select p.lot_id, count(*) n, jsonb_agg(u.value order by u.o) units, min(u.o) first
                  from jsonb_array_elements(v_units) with ordinality u (value, o)
                  left join lateral (
                    select tu.lot_id from public.stock_tagged_units tu
                     where tu.workspace_id = p_workspace_id and tu.item_id = v_item.id
                       and tu.id = coalesce(
                             case when coalesce(u.value ->> 'piece_id', '') <> '' then (u.value ->> 'piece_id')::uuid end,
                             (select tg.piece_id from public.stock_tags tg
                               where tg.workspace_id = p_workspace_id and tg.state = 'active' and tg.owner_kind = 'piece'
                                 and tg.code = public.stock_tag_normalize(u.value ->> 'tag')))) p on true
                 group by p.lot_id) g;
        if v_fact::boolean then
          raise exception 'a named piece is not in stock' using errcode = 'DKG22', detail = v_line_id::text;
        end if;
      else
        -- the stock path's own choice: the earliest expiry first, a part per lot
        for t in select * from public.stock_take(p_workspace_id, v_item.id, v_from, v_inv_qty, v_var) loop
          if t.lot_id is null then
            perform public.refuse('DKG03', public.stock_short_facts(v_item.id, v_from, v_inv_qty - t.quantity, v_inv_qty),
              'not enough in stock');
          end if;
          v_parts := v_parts || jsonb_build_array(v_base || jsonb_build_object(
            'lot_id', t.lot_id, 'quantity', trim_scale(t.quantity)::text, 'unit', v_item.inventory_unit));
        end loop;
      end if;
    end if;
    insert into public.goods_delivery_lines (workspace_id, delivery_id, line_id, quantity)
    values (p_workspace_id, v_delivery, v_line_id, v_qty) returning id into v_dl;
    perform set_config('deskilo.invoice_links', case when v_invoice is not null then 'on' else 'off' end, true);
    -- the one place a delivery is named as a sale's document (stock_apply_lines refuses it from anyone else)
    perform set_config('deskilo.delivery_links', case when v_invoice is null then 'on' else 'off' end, true);
    v_moved := public.stock_apply_lines(p_workspace_id, v_actor.id,
      md5('delivery_sale:' || v_delivery::text || ':' || v_line_id::text)::uuid, v_parts, 'sale', now(),
      case when v_invoice is not null then jsonb_build_object('invoice_id', v_invoice)
           else jsonb_build_object('goods_delivery_id', v_delivery) end, 'generic');
    exception when sqlstate 'DKG03' then
      get stacked diagnostics v_detail = pg_exception_detail;
      -- a shortage of another kind (goods packed in a unit) names no place: it passes as it is
      if coalesce(v_detail, '') not like '{%"place"%' then
        raise;
      end if;
      v_short := v_detail::jsonb;
      -- nothing of this delivery stays moved, so what its earlier lines took of the item is there, and is asked for too
      select coalesce(sum(m.quantity), 0) into v_taken
        from public.goods_delivery_lines dl
        join public.goods_delivery_movements gm on gm.delivery_line_id = dl.id
        join public.stock_movements m on m.id = gm.movement_id
       where dl.delivery_id = v_delivery and m.item_id = v_item.id and m.variant_id is not distinct from v_var
         and m.from_location_id = v_from and (v_lot is null or m.lot_id = v_lot);
      perform public.refuse('DKG03', v_short || jsonb_build_object(
        'have', trim_scale((v_short ->> 'have')::numeric + v_taken)::text,
        'asked', trim_scale((v_short ->> 'asked')::numeric + v_taken)::text), 'not enough in stock');
    end;
    perform set_config('deskilo.invoice_links', 'off', true);
    perform set_config('deskilo.delivery_links', 'off', true);
    insert into public.goods_delivery_movements (workspace_id, delivery_line_id, movement_id)
    select p_workspace_id, v_dl, (mv ->> 'id')::uuid from jsonb_array_elements(v_moved) mv;
    v_out := v_out || jsonb_build_array(jsonb_build_object(
      'line_id', v_line_id, 'quantity', trim_scale(v_qty)::text, 'left', trim_scale(v_left - v_qty)::text));
  end loop;
  return jsonb_build_object('delivery_id', v_delivery, 'replayed', false, 'lines', v_out);
end
$function$
