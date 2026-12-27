-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.accept_counterpart_v1(p_workspace_id uuid, p_id uuid, p_version integer, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_got record;
  v_row public.interworkspace_orders;
begin
  if auth.uid() is null then raise exception 'a proposal is answered by whoever writes such orders' using errcode = 'DKN01'; end if;
  if public.mcp_is_delegated() then
    raise exception 'a proposal is answered in the app by whoever writes such orders' using errcode = 'DKN01';
  end if;
  v_got := public.interworkspace_received(p_workspace_id, p_id);
  v_row := v_got.found_order;
  if p_request_id is null then raise exception 'a request id is required' using errcode = 'DKQ06', detail = 'request'; end if;
  if v_row.state = 'linked' and v_row.version = p_version then
    return jsonb_build_object('id', v_row.id, 'state', 'linked', 'version', v_row.version,
      'kind', case v_row.origin when 'purchase_order' then 'sales_order' else 'purchase_order' end,
      'document_id', case v_row.origin when 'purchase_order' then v_row.sales_order_id else v_row.purchase_order_id end);
  end if;
  perform public.require_feature(p_workspace_id, 'interWorkspaceOrders');
  return public.interworkspace_accept(v_row, v_got.me, p_version, p_request_id, false);
end;
$function$
