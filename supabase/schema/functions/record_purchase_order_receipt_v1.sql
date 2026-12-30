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
  v_rejected numeric;
  v_reason text;
  v_link public.interworkspace_orders;
  v_replaced numeric;
begin
  v_me := public.purchase_order_actor(p_workspace_id);
  if p_request_id is null or p_received_on is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a delivery has its day and a request id');
  end if;
  if coalesce(jsonb_typeof(p_lines), '') <> 'array' or jsonb_array_length(p_lines) not between 1 and 200 then
    perform public.refuse('DKG32', '{"reason": "no_lines"}', 'a delivery brings at least one line');
  end if;
  v_digest := md5(p_order_id::text || coalesce(p_revision, 0)::text || p_received_on::text
                  || p_lines::text || coalesce(p_note, ''));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_receipt', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order'); end if;
  if v_order.state not in ('sent', 'partly_received') then
    perform public.refuse('DKG32', jsonb_build_object('state', v_order.state, 'reason', 'not_sent'), 'only a sent order receives its goods');
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  if p_received_on > (public.business_now(p_workspace_id) at time zone coalesce(
       (select nullif(w.timezone, '') from public.workspaces w where w.id = p_workspace_id), 'UTC'))::date then
    perform public.refuse('DKG32', '{"reason": "future"}', 'a delivery is not dated in the future');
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
  -- on a linked order the supplier says what is sent again, once it has the goods back
  select x.* into v_link from public.interworkspace_orders x
   where x.purchase_order_id = v_order.id and x.state = 'linked' and public.interworkspace_tells(x) limit 1;
  if v_link.id is not null and exists (select 1 from jsonb_array_elements(p_lines) x where x.value -> 'again' = 'true'::jsonb) then
    perform public.refuse('DKG32', '{"reason": "linked"}', 'the supplier says itself which refused goods it sends again');
  end if;
  insert into public.purchase_order_receipts (workspace_id, order_id, received_on, note, actor_member_id)
  values (p_workspace_id, v_order.id, p_received_on, left(btrim(coalesce(p_note, '')), 500), v_me)
  returning id into v_receipt;
  for e in select value from jsonb_array_elements(p_lines) loop
    select * into v_line from public.purchase_order_lines
     where order_id = v_order.id and line_no = (e ->> 'line_no')::int for update;
    if v_line.id is null then perform public.refuse('DKX12', jsonb_build_object('line_no', (e ->> 'line_no')::int, 'problem', 'unknown'), 'unknown order line'); end if;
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
    update public.purchase_order_lines
       set received_quantity = received_quantity + v_qty, rejected_quantity = rejected_quantity + v_rejected
     where id = v_line.id;
    -- the supplier may have said before this booking that the goods refused in it are sent again
    v_replaced := v_line.replaced_quantity;
    if v_link.id is not null then
      select greatest(v_replaced, least(coalesce(b.refused_again, 0), v_line.rejected_quantity + v_rejected)) into v_replaced
        from (select 1) one left join public.interworkspace_refused_back(v_link) b on b.line_id = v_line.id;
    end if;
    if v_line.received_quantity + v_line.rejected_quantity - v_replaced + v_qty + v_rejected > v_line.quantity then
      perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_ordered',
          'left', v_line.quantity - v_line.received_quantity - v_line.rejected_quantity + v_line.replaced_quantity),
        format('line %s would receive more than was ordered', v_line.line_no));
    end if;
    insert into public.purchase_order_receipt_lines
      (workspace_id, receipt_id, order_line_id, quantity, rejected_quantity, rejection_reason)
    values (p_workspace_id, v_receipt, v_line.id, v_qty, v_rejected, v_reason);
    -- goods arrive before it is known that others come for them: a delivery never brings more than was open
    if v_link.id is null and e -> 'again' = 'true'::jsonb then
      v_replaced := v_replaced + v_rejected;
    end if;
    update public.purchase_order_lines set replaced_quantity = v_replaced where id = v_line.id and replaced_quantity <> v_replaced;
  end loop;
  update public.purchase_orders
     set state = public.purchase_order_arrival_state(v_order.id),
         revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_receipt', v_digest,
    public.purchase_order_json(v_order.id) || jsonb_build_object('receipt_id', v_receipt));
end;
$function$
