-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mark_purchase_order_sent_v1(p_workspace_id uuid, p_order_id uuid, p_revision integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_digest text := md5(p_order_id::text || coalesce(p_revision, 0)::text);
  v_done jsonb;
  v_order public.purchase_orders;
begin
  perform public.purchase_order_actor(p_workspace_id);
  if p_request_id is null then raise exception 'a request id is required' using errcode = '22023'; end if;
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'order_sent', v_digest);
  if v_done is not null then return v_done; end if;
  perform public.interworkspace_hold(p_workspace_id, null, p_order_id);
  select * into v_order from public.purchase_orders
   where id = p_order_id and workspace_id = p_workspace_id for update;
  if v_order.id is null then raise exception 'unknown purchase order' using errcode = '22023'; end if;
  perform public.remote_order_no_other_way(v_order.id);
  if v_order.state <> 'draft' then
    raise exception 'only a draft purchase order is sent' using errcode = '22023';
  end if;
  if v_order.revision <> coalesce(p_revision, -1) then
    raise exception 'stale revision' using errcode = '40001';
  end if;
  perform public.purchase_order_no_send_in_flight(v_order.id);
  update public.purchase_orders
     set state = 'sent', sent_at = public.business_now(p_workspace_id), sent_via = 'print', revision = revision + 1
   where id = v_order.id;
  return public.purchase_request_end(p_workspace_id, p_request_id, 'order_sent', v_digest,
                                     public.purchase_order_json(v_order.id));
end;
$function$
