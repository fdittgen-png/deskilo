-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_tells(p_order interworkspace_orders)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(p_order.state = 'linked' and public.interworkspace_stands(p_order)
    and public.feature_effective(p_order.workspace_id, 'interWorkspaceOrders') and public.feature_effective(p_order.buyer_workspace_id, 'interWorkspaceOrders'), false);
$function$
