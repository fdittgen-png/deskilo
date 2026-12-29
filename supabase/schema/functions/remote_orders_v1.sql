-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_orders_v1(p_workspace_id uuid, p_document_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_buys boolean := public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, 'managePurchases');
  v_sells boolean := public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, 'issueInvoices');
begin
  if public.mcp_is_delegated() or (v_buys or v_sells) is not true then
    raise exception 'not allowed to read the orders with other servers' using errcode = 'DKN01';
  end if;
  return coalesce((select jsonb_agg(public.remote_order_json(o) order by o.created_datetime desc, o.id)
    from (select r.* from public.remote_orders r where r.workspace_id = p_workspace_id and (r.side = 'buyer' and v_buys or r.side = 'seller' and v_sells)
             and (p_document_id is null or p_document_id in (r.purchase_order_id, r.sales_order_id))
           order by (r.state = 'open' or r.state = 'check' and r.seen_at is null) desc, r.created_datetime desc, r.id limit 100) o), '[]');
end;
$function$
