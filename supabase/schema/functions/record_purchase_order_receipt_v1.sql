-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.record_purchase_order_receipt_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_received_on date, p_lines jsonb, p_note text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  v_order public.purchase_orders;
  v_receipt uuid;
  e jsonb;
  v_line public.purchase_order_lines;
  v_qty numeric;
  v_complete boolean;
  v_rejected numeric;
  v_reason text;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_received_on is null then
    raise exception 'a delivery has its day and a request id' using errcode = '22023';
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 200 then
    raise exception 'a delivery brings at least one line' using errcode = '22023';
  end if;
  v_digest := md5(p_order_id::text || coalesce(p_revision, 0)::text || p_received_on::text
                  || p_lines::text || coalesce(p_note, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_receipt', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then raise exception 'unknown purchase order' using errcode = '22023'; end if;
  if v_order.state not in ('sent', 'partly_received') then
    raise exception 'only a sent order receives its goods' using errcode = '22023';
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  if p_received_on > (now() at time zone coalesce(
       (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date then
    raise exception 'a delivery is not dated in the future' using errcode = '22023';
  end if;
  -- #4973: each order line once, each quantity at most six decimals: refused before anything is written
  for e in select jsonb_build_object('line_no', (x.value ->> 'line_no')::int)
             from jsonb_array_elements(p_lines) x
            where x.value ->> 'line_no' is not null
            group by (x.value ->> 'line_no')::int having count(*) > 1
            order by (x.value ->> 'line_no')::int limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'duplicate'),
      format('line %s is named twice in one delivery', e ->> 'line_no'));
  end loop;
  for e in select x.value from jsonb_array_elements(p_lines) with ordinality x
            where scale(nullif(x.value ->> 'quantity', '')::numeric) > 6
               or scale(nullif(x.value ->> 'rejected_quantity', '')::numeric) > 6
            order by x.ordinality limit 1 loop
    perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'scale'),
      format('line %s has a quantity with more than six decimals', e ->> 'line_no'));
  end loop;
  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)
  values (p_workspace_id, v_order.id, p_received_on, left(btrim(coalesce(p_note, '')), 500), v_me)
  returning id into v_receipt;
  for e in select value from jsonb_array_elements(p_lines) loop
    select * into v_line from public.purchase_order_lines
     where order_id = v_order.id and line_no = (e ->> 'line_no')::int for update;
    if v_line.id is null then raise exception 'unknown order line' using errcode = '22023'; end if;
    -- #4968: what was accepted, and what was rejected with its reason; only the accepted goods are received
    v_qty := coalesce(nullif(e ->> 'quantity', '')::numeric, 0);
    v_rejected := coalesce(nullif(e ->> 'rejected_quantity', '')::numeric, 0);
    v_reason := left(btrim(coalesce(e ->> 'rejection_reason', '')), 300);
    if v_qty < 0 or v_rejected < 0 or v_qty + v_rejected <= 0 then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'),
        format('line %s is received in a quantity above zero', v_line.line_no));
    end if;
    if v_rejected > 0 and v_reason = '' then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'reason'),
        format('line %s rejects goods without saying why', v_line.line_no));
    end if;
    if v_line.received_quantity + v_line.rejected_quantity + v_qty + v_rejected > v_line.quantity then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_ordered',
          'left', v_line.quantity - v_line.received_quantity - v_line.rejected_quantity),
        format('line %s would receive more than was ordered', v_line.line_no));
    end if;
    insert into public.purchase_order_receipt_lines
      (workspace_id, receipt_id, order_line_id, quantity, rejected_quantity, rejection_reason)
    values (p_workspace_id, v_receipt, v_line.id, v_qty, v_rejected, v_reason);
    update public.purchase_order_lines
       set received_quantity = received_quantity + v_qty, rejected_quantity = rejected_quantity + v_rejected
     where id = v_line.id;
  end loop;
  select bool_and(l.received_quantity + l.rejected_quantity >= l.quantity) into v_complete
    from public.purchase_order_lines l where l.order_id = v_order.id;
  update public.purchase_orders
     set state = case when v_complete then 'received' else 'partly_received' end,
         revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_receipt', v_digest,
    public.purchase_order_json(v_order.id) || jsonb_build_object('receipt_id', v_receipt));
end;
$function$
