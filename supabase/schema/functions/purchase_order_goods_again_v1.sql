-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_order_goods_again_v1(p_workspace_id uuid, p_order_id uuid, p_line_no integer, p_quantity numeric, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_digest text := md5(p_order_id::text || ':' || coalesce(p_line_no, 0)::text || ':' || coalesce(trim_scale(p_quantity), -1)::text);
  v_done jsonb;
  v_order public.purchase_orders;
  v_line public.purchase_order_lines;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if p_request_id is null then
    perform public.refuse('DKG32', '{"reason": "no_request"}', 'a request id is required');
  end if;
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_goods_again', v_digest);
  if v_done is not null then return v_done; end if;
  select * into v_order from public.purchase_orders o where o.id = p_order_id and o.workspace_id = p_workspace_id for update;
  if v_order.id is null then
    perform public.refuse('DKG32', '{"reason": "unknown"}', 'unknown purchase order');
  end if;
  if v_order.closed_at is not null then
    perform public.refuse('DKG32', '{"reason": "closed"}', 'the rest of this purchase order is closed');
  end if;
  if v_order.state = 'cancelled' then
    perform public.refuse('DKG32', '{"reason": "cancelled"}', 'nothing more comes on a cancelled purchase order');
  end if;
  if v_order.state = 'draft' then
    perform public.refuse('DKG32', '{"state": "draft", "reason": "not_sent"}', 'only a sent order receives its goods');
  end if;
  if exists (select 1 from public.interworkspace_orders x where x.purchase_order_id = v_order.id and x.state = 'linked' and public.interworkspace_tells(x)) then
    perform public.refuse('DKG32', '{"reason": "linked"}', 'the supplier says itself which refused goods it sends again');
  end if;
  select * into v_line from public.purchase_order_lines l where l.order_id = v_order.id and l.line_no = p_line_no for update;
  if v_line.id is null then
    perform public.refuse('DKX12', jsonb_build_object('line_no', p_line_no, 'problem', 'unknown'), 'unknown order line');
  end if;
  if p_quantity is null or p_quantity < 0 then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'quantity'), 'how much comes again is zero or more');
  end if;
  if scale(p_quantity) > 6 then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'scale'), 'a quantity has at most six decimals');
  end if;
  if p_quantity > v_line.rejected_quantity then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'more_than_refused', 'left', v_line.rejected_quantity),
      'no more comes again than was refused');
  end if;
  if v_line.received_quantity + v_line.rejected_quantity - p_quantity > v_line.quantity then
    perform public.refuse('DKX12', jsonb_build_object('line_no', v_line.line_no, 'problem', 'came_again',
      'left', v_line.received_quantity + v_line.rejected_quantity - v_line.quantity), 'goods already arrived in the place of the refused ones');
  end if;
  if p_quantity <> v_line.replaced_quantity then
    update public.purchase_order_lines l set replaced_quantity = p_quantity where l.id = v_line.id;
    update public.purchase_orders o set state = public.purchase_order_arrival_state(o.id), revision = o.revision + 1 where o.id = v_order.id;
  end if;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_goods_again', v_digest, public.purchase_order_json(v_order.id));
end;
$function$
