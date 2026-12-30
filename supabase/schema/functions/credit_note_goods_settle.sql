-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.credit_note_goods_settle(p_workspace_id uuid, p_actor uuid, p_credit_id uuid, p_goods jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_documents uuid[];
  v_open uuid[];
  v_orders uuid[];
  v_order uuid;
  v_return uuid := md5('credit_note_goods_gone:' || p_credit_id::text)::uuid;
  v_rows jsonb := '[]'::jsonb;
  v_parts jsonb;
  v_moved jsonb;
  g record;
begin
  -- the documents, the items, the movements, each in id order, as a return by the stock door takes them; then the buyers' orders
  select array_agg(distinct x.id) into v_documents
    from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
    join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
    join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
    join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
   cross join lateral public.goods_again_documents(p_workspace_id, d.source_kind, d.source_id) x;
  perform 1 from public.invoices i where i.workspace_id = p_workspace_id and i.id = any (v_documents) order by i.id for update;
  perform 1 from public.customer_orders o where o.workspace_id = p_workspace_id and o.id = any (v_documents) order by o.id for update;
  perform 1 from public.services s where s.workspace_id = p_workspace_id and s.id in (
    select m.item_id from public.credit_note_goods_back(p_workspace_id, p_credit_id) b join public.stock_movements m on m.id = b.movement_id) order by s.id for update;
  perform 1 from public.stock_movements m where m.workspace_id = p_workspace_id and m.id in (
    select unnest(array[b.movement_id, b.sale_id]) from public.credit_note_goods_back(p_workspace_id, p_credit_id) b) order by m.id for update;
  perform 1 from public.purchase_orders p where p.id in (
    select a.purchase_order_id from public.credit_note_goods_back(p_workspace_id, p_credit_id) b
      join public.goods_delivery_movements gm on gm.workspace_id = p_workspace_id and gm.movement_id = b.sale_id
      join public.goods_delivery_lines gl on gl.workspace_id = p_workspace_id and gl.id = gm.delivery_line_id
      join public.goods_deliveries d on d.workspace_id = p_workspace_id and d.id = gl.delivery_id
     cross join lateral public.goods_again_accepted(p_workspace_id, d.source_kind, d.source_id, gl.line_id) a) order by p.id for update;

  perform public.invoice_goods_answers_check(p_workspace_id, p_credit_id, p_goods);
  select array_agg(distinct b.reversal_id), array_agg(distinct x.closed_order_id) filter (where x.closed_order_id is not null) into v_open, v_orders
    from public.credit_note_goods_lines(p_workspace_id, p_credit_id) x
    join public.credit_note_goods_back(p_workspace_id, p_credit_id) b on b.line_id = x.line_id and b.still > 0
   where x.may_go_again and exists (select 1 from jsonb_array_elements(p_goods) a where a ->> 'line_id' = x.line_id and a ->> 'goods' = 'here');

  for g in select x.* from public.credit_note_goods_lines(p_workspace_id, p_credit_id) x
            where exists (select 1 from jsonb_array_elements(p_goods) a where a ->> 'line_id' = x.line_id and a ->> 'goods' = 'gone') order by x.line_id loop
    begin
      select jsonb_agg(jsonb_strip_nulls(jsonb_build_object('item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
               'from', m.to_location_id, 'to', m.from_location_id, 'quantity', trim_scale(b.still)::text, 'line_no', b.no, 'expired_ack', true,
               'units', u.units)) order by b.no),
             bool_or(u.units is not null and jsonb_array_length(u.units) <> b.still
                     or u.units is null and exists (select 1 from public.stock_movement_units mu where mu.movement_id = m.id))::text::jsonb
        into v_parts, v_moved
        from (select y.*, row_number() over (order by y.movement_id) as no
                from public.credit_note_goods_back(p_workspace_id, p_credit_id) y where y.line_id = g.line_id and y.still > 0) b
        join public.stock_movements m on m.workspace_id = p_workspace_id and m.id = b.movement_id
       cross join lateral (select jsonb_agg(jsonb_build_object('piece_id', l.unit_id) order by l.unit_id) as units
                             from public.stock_movement_pieces_left(p_workspace_id, m.id) l) u;
      -- a named piece that is not at the place any more
      if v_moved = 'true'::jsonb then
        raise exception 'pieces are not there' using errcode = 'DKG22';
      end if;
      v_moved := public.stock_apply_lines(p_workspace_id, p_actor, md5('credit_note_goods_gone:' || p_credit_id::text || ':' || g.line_id)::uuid,
        v_parts, 'correction', public.business_now(p_workspace_id), jsonb_build_object('invoice_id', p_credit_id), 'return');
    exception when sqlstate 'DKG03' or sqlstate 'DKG05' or sqlstate 'DKG22' or sqlstate 'DKG23' or sqlstate 'DKG25' or sqlstate 'DKG26' then
      raise exception 'the goods of this credit note are not at their place any more' using errcode = 'DKI04',
        detail = jsonb_build_object('reason', 'goods_not_there', 'goods', g.name, 'place', coalesce(g.place, ''))::text;
    end;
    select v_rows || jsonb_agg(jsonb_build_object('source', b.movement_id, 'movement', mv ->> 'id', 'quantity', trim_scale(b.still)::text,
             'line', md5('credit_note_goods_gone_line:' || p_credit_id::text || ':' || b.movement_id::text)::uuid) order by b.no) into v_rows
      from (select y.*, row_number() over (order by y.movement_id) as no
              from public.credit_note_goods_back(p_workspace_id, p_credit_id) y where y.line_id = g.line_id and y.still > 0) b
      join jsonb_array_elements(v_moved) mv on (mv ->> 'line_no')::int = b.no;
  end loop;
  if jsonb_array_length(v_rows) > 0 then
    insert into public.stock_returns (workspace_id, return_id, kind, digest, request_id, actor_member_id, occurred_at, result)
    values (p_workspace_id, v_return, 'correction', md5('credit_note_goods_gone:' || p_credit_id::text), v_return, p_actor, public.business_now(p_workspace_id),
            jsonb_build_object('return_id', v_return, 'kind', 'correction', 'invoice_id', p_credit_id, 'lines', (
              select jsonb_agg(jsonb_build_object('return_line_id', x ->> 'line', 'movement_id', x ->> 'movement',
                       'source_movement_id', x ->> 'source', 'quantity', x ->> 'quantity')) from jsonb_array_elements(v_rows) x)));
    insert into public.stock_reversals (workspace_id, return_id, return_line_id, kind, source_movement_id, movement_id, quantity)
    select p_workspace_id, v_return, (x ->> 'line')::uuid, 'correction', (x ->> 'source')::uuid, (x ->> 'movement')::uuid, (x ->> 'quantity')::numeric
      from jsonb_array_elements(v_rows) x;
  end if;
  perform public.stock_reversals_go_again(p_workspace_id, v_open);
  foreach v_order in array coalesce(v_orders, '{}') loop
    perform public.customer_order_open_again(p_workspace_id, p_actor, v_order, p_credit_id);
  end loop;
end;
$function$
