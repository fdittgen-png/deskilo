-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.cancel_customer_order_core(p_workspace_id uuid, p_actor uuid, p_order_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_actor public.members;
  v_o public.customer_orders;
begin
  select * into v_actor from public.members m where m.id = p_actor;
  perform public.interworkspace_hold(p_workspace_id, p_order_id, null);
  select * into v_o from public.customer_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_o.id is null then raise exception 'unknown order' using errcode = 'DKQ01'; end if;
  if v_o.status <> 'confirmed' then
    raise exception 'only a confirmed order that was not invoiced is cancelled' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id
                and (select bool_and(gl.quantity <= public.goods_delivery_line_again(gl)) from public.goods_delivery_lines gl
                      where gl.workspace_id = d.workspace_id and gl.delivery_id = d.id) is not true) then
    raise exception 'goods were delivered from this order: invoice it' using errcode = 'DKQ03';
  end if;
  if exists (select 1 from public.goods_deliveries d
              where d.workspace_id = p_workspace_id and d.source_kind = 'order' and d.source_id = v_o.id)
     and exists (select 1 from public.interworkspace_orders l join public.purchase_orders p on p.id = l.purchase_order_id
                  where l.sales_order_id = v_o.id and public.interworkspace_tells(l) and (p.state = 'received' or p.closed_at is not null and p.state <> 'cancelled')) then
    raise exception 'the order of the buyer is complete or closed and is not cancelled: neither is this one' using errcode = 'DKQ03', detail = 'buyer_done';
  end if;
  if char_length(coalesce(btrim(p_reason), '')) > 500 then
    raise exception 'the reason is too long' using errcode = 'DKQ06', detail = 'reason';
  end if;
  delete from public.customer_order_revisions r where r.order_id = v_o.id and r.status = 'draft';
  update public.customer_orders
     set status = 'cancelled', cancelled_at = public.business_now(p_workspace_id), cancel_reason = coalesce(btrim(p_reason), ''),
         cancelled_by_member_id = v_actor.id
   where id = v_o.id;
  return jsonb_build_object('order_id', v_o.id, 'status', 'cancelled');
end
$function$
