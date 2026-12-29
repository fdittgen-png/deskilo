-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_hold(p_workspace_id uuid, p_sales_order_id uuid, p_purchase_order_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_row public.interworkspace_orders;
begin
  perform public.remote_order_hold(p_workspace_id, p_sales_order_id, p_purchase_order_id);
  select * into v_row from public.interworkspace_orders o where o.state in ('proposed', 'linked')
     and (o.workspace_id = p_workspace_id and o.sales_order_id = p_sales_order_id
          or o.buyer_workspace_id = p_workspace_id and o.purchase_order_id = p_purchase_order_id) limit 1;
  if v_row.id is null then return; end if;
  perform public.business_link_pair_lock(v_row.workspace_id, v_row.buyer_workspace_id);
  perform 1 from public.interworkspace_orders o where o.id = v_row.id for update;
end;
$function$
