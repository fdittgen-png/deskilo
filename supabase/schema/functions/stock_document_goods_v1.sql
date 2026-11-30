-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_document_goods_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_limit integer DEFAULT 50, p_after jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_order_ids uuid[];
  v_layer text;
  v_known boolean;
  v_at timestamptz; v_after_id uuid;
  v_rows jsonb; v_n int;
begin
  perform public.stock_trace_reader(p_workspace_id);
  if p_limit is null or p_limit < 1 or p_limit > 200 then
    raise exception 'invalid page size' using errcode = 'DKG09';
  end if;
  v_layer := case p_kind when 'order' then 'order' when 'bill' then 'bill' when 'payment' then 'payment' end;
  if v_layer is null then
    raise exception 'unknown document kind' using errcode = 'DKG09';
  end if;
  -- the document's own right first, and the right of every layer the walk to the goods passes through
  -- (a payment reaches its bills, a bill its order, an order its receipts): without any of them the
  -- answer is the same whether or not the document exists, and nothing of a layer the caller may
  -- not read (its ids included) is returned
  if not public.stock_trace_may(p_workspace_id, v_layer)
     or (p_kind = 'payment' and not public.stock_trace_may(p_workspace_id, 'bill'))
     or not public.stock_trace_may(p_workspace_id, 'order') then
    return jsonb_build_object('state', 'unavailable', 'goods', '[]'::jsonb, 'more', false);
  end if;
  if p_after is not null then
    begin
      v_at := (p_after ->> 'at')::timestamptz; v_after_id := (p_after ->> 'id')::uuid;
    exception when others then
      raise exception 'invalid cursor' using errcode = 'DKG09';
    end;
  end if;
  if p_kind = 'order' then
    select array_agg(id) into v_order_ids from public.purchase_orders
     where id = p_id and workspace_id = p_workspace_id;
    v_known := v_order_ids is not null;
  elsif p_kind = 'bill' then
    select coalesce(array_agg(d.purchase_order_id) filter (where d.purchase_order_id is not null), '{}')
      into v_order_ids
      from public.purchase_documents d where d.id = p_id and d.workspace_id = p_workspace_id;
    v_known := exists (select 1 from public.purchase_documents d where d.id = p_id and d.workspace_id = p_workspace_id);
  else
    v_known := exists (select 1 from public.outgoing_payments p where p.id = p_id and p.workspace_id = p_workspace_id);
    select coalesce(array_agg(distinct d.purchase_order_id) filter (where d.purchase_order_id is not null), '{}')
      into v_order_ids
      from public.purchase_settlement_allocations a
      join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
      join public.purchase_documents d on d.id = o.purchase_id and d.workspace_id = o.workspace_id
     where a.workspace_id = p_workspace_id and a.payment_id = p_id;
  end if;
  if not v_known then
    raise exception 'unknown document' using errcode = 'DKG07';
  end if;
  if coalesce(array_length(v_order_ids, 1), 0) = 0 then
    -- a bill or payment that no recorded order link reaches: not linked, which is not "no goods"
    return jsonb_build_object('state', 'not_linked', 'goods', '[]'::jsonb, 'more', false);
  end if;
  select coalesce(jsonb_agg(q.j order by q.occurred_at, q.mid), '[]'::jsonb), count(*)
    into v_rows, v_n
    from (
      select m.occurred_at, m.id as mid, jsonb_build_object(
               'movement_id', m.id, 'item_id', m.item_id, 'variant_id', m.variant_id, 'lot_id', m.lot_id,
               'to_location_id', m.to_location_id, 'quantity', m.quantity::text,
               'entered_unit', m.entered_unit, 'entered_quantity', m.entered_quantity::text,
               'occurred_at', m.occurred_at, 'reason', m.reason,
               'receipt_id', a.receipt_id, 'order_id', r.order_id) as j
        from public.stock_receipt_allocations a
        join public.purchase_order_receipts r on r.id = a.receipt_id and r.workspace_id = a.workspace_id
        join public.stock_movements m on m.id = a.movement_id and m.workspace_id = a.workspace_id
       where a.workspace_id = p_workspace_id and r.order_id = any (v_order_ids)
         and (v_at is null or (m.occurred_at, m.id) > (v_at, v_after_id))
       order by m.occurred_at, m.id
       limit p_limit + 1) q;
  -- one more than asked tells whether anything follows
  return jsonb_build_object(
    'state', 'listed',
    'goods', (select coalesce(jsonb_agg(e), '[]'::jsonb) from (
                select e from jsonb_array_elements(v_rows) with ordinality t(e, o) where o <= p_limit order by o) z),
    'more', v_n > p_limit,
    'next', case when v_n > p_limit then jsonb_build_object(
              'at', (v_rows -> (p_limit - 1)) ->> 'occurred_at', 'id', (v_rows -> (p_limit - 1)) ->> 'movement_id') end);
end;
$function$
