-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_rights(p_workspace_id uuid, OUT sells boolean, OUT buys boolean, OUT adds boolean)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select f.yes and public.feature_effective(p_workspace_id, 'salesOrders') and public.has_permission(p_workspace_id, 'issueInvoices'),
         f.yes and public.feature_effective(p_workspace_id, 'purchases') and public.feature_effective(p_workspace_id, 'purchaseOrders')
           and public.has_permission(p_workspace_id, 'managePurchases'),
         f.yes and public.feature_effective(p_workspace_id, 'purchases') and public.feature_effective(p_workspace_id, 'purchaseOrders')
           and public.has_permission(p_workspace_id, 'managePurchases') and public.feature_effective(p_workspace_id, 'stockManagement')
           and public.has_permission(p_workspace_id, 'manageServices') and public.has_permission(p_workspace_id, 'manageStock')
    from (select auth.uid() is not null and not public.mcp_is_delegated()
                 and public.feature_effective(p_workspace_id, 'interWorkspaceOrders') as yes) f;
$function$
