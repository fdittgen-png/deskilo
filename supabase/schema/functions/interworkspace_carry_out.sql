-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_carry_out(p_workspace_id uuid, p_order interworkspace_orders, p_change interworkspace_changes, p_me uuid, p_request_id uuid, p_automatic boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_sale public.customer_orders;
  v_purchase public.purchase_orders;
  v_refusal text;
  v_detail jsonb := '{}';
  r record;
begin
  if p_change.side = 'seller' then
    -- an e-mail that may be on its way is decided first; the change waits on
    perform public.purchase_order_no_send_in_flight(p_order.purchase_order_id);
    if p_change.kind = 'revise' then
      select * into r from public.interworkspace_into_purchase_order(p_order, p_change.id, p_change.payload, p_me, p_request_id);
      v_refusal := r.refusal;
      v_detail := r.detail;
    else
      select * into v_purchase from public.purchase_orders o where o.id = p_order.purchase_order_id for update;
      if v_purchase.id is not null and v_purchase.state <> 'cancelled' then
        begin
          perform public.cancel_purchase_order_core(p_workspace_id, p_me, v_purchase.id, v_purchase.revision,
            coalesce(nullif(left(p_change.reason, 300), ''), p_order.payload ->> 'reference', '-'), md5(p_request_id::text || ':cancel')::uuid);
        exception when sqlstate '22023' or sqlstate 'DKG32' then
          v_refusal := case v_purchase.state when 'received' then 'received' else 'closed' end;
        end;
      end if;
    end if;
  elsif p_change.kind = 'revise' then
    perform public.interworkspace_into_sales_draft(p_order, p_me, p_change.payload, p_request_id);
    update public.interworkspace_changes c set agreed_by = p_me, agreed_at = public.business_now(p_workspace_id), answered_request_id = p_request_id, automatic = p_automatic where c.id = p_change.id;
    perform public.interworkspace_settle(p_order.id);
    return public.interworkspace_told(p_workspace_id, p_order.id, p_change.id);
  else
    select * into v_sale from public.customer_orders o where o.id = p_order.sales_order_id for update;
    if v_sale.status = 'draft' then
      perform public.discard_customer_order_draft_core(p_workspace_id, p_me, v_sale.id);
    elsif v_sale.status <> 'cancelled' then
      begin
        perform public.cancel_customer_order_core(p_workspace_id, p_me, v_sale.id, p_change.reason);
      exception when sqlstate 'DKQ03' then
        v_refusal := case v_sale.status when 'invoiced' then 'invoiced' else 'delivered' end;
      end;
    end if;
  end if;
  update public.interworkspace_changes c set state = case when v_refusal is null then 'applied' else 'refused' end, refusal = coalesce(v_refusal, ''),
    agreed_by = p_me, agreed_at = coalesce(c.agreed_at, public.business_now(p_workspace_id)), answered_by = p_me, answered_at = public.business_now(p_workspace_id), answered_request_id = p_request_id,
    automatic = p_automatic where c.id = p_change.id;
  perform public.interworkspace_settle(p_order.id, v_refusal, v_detail);
  return public.interworkspace_told(p_workspace_id, p_order.id, p_change.id);
end;
$function$
