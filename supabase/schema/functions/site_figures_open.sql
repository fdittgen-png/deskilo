-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_figures_open(p_workspace_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(f.figure), '{}')
    from (values
      ('bookings', array['workspaceStatus'],
       public.kpi_readable(p_workspace_id, 'sales.revenue_by_kind') and public.kpi_readable(p_workspace_id, 'sales.room_margin')),
      ('rentals', array['spaceRental', 'moneyTab'], public.has_permission(p_workspace_id, 'manageBilling')),
      ('classes', array['workspaceOverview', 'sessions'],
       public.kpi_readable(p_workspace_id, 'sessions.sales_invoiced') and public.kpi_readable(p_workspace_id, 'sessions.sales_received')
       and public.kpi_readable(p_workspace_id, 'sessions.value')),
      ('costs', array['purchaseAnalytics'], public.kpi_readable(p_workspace_id, 'finance.cost_allocation')),
      ('hours', array['capacityKpi'], public.kpi_readable(p_workspace_id, 'capacity.seat_utilisation')),
      ('goods', array['stockManagement'],
       public.stock_sees_cost(p_workspace_id)
       and (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock'))
       and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'))
    ) f(figure, functions, allowed)
   where auth.uid() is not null and not public.mcp_is_delegated() and public.feature_effective(p_workspace_id, 'multiSite')
     and f.allowed and (select bool_and(public.feature_effective(p_workspace_id, k)) from unnest(f.functions) k)
$function$
