-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_line_says_no_code(p_order purchase_orders, p_item uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select case when p_item is null or p_order.state not in ('draft', 'sent') then false
    else exists (select 1 from public.party_links k where k.workspace_id = p_order.workspace_id and k.supplier_id = p_order.supplier_id and k.state = 'confirmed')
     and public.feature_effective(p_order.workspace_id, 'interWorkspaceOrders') is true
     and not exists (select 1 from public.interworkspace_orders x where x.purchase_order_id = p_order.id and x.state = 'linked')
     and (select c.several from public.interworkspace_purchase_code(p_order.workspace_id, p_order.supplier_id, p_item) c) end;
$function$
