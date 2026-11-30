-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_trace_may(p_workspace_id uuid, p_layer text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case p_layer
    when 'order' then (public.has_permission(p_workspace_id, 'managePurchases')
                       or public.has_permission(p_workspace_id, 'viewFinances'))
                      and public.feature_effective(p_workspace_id, 'purchaseOrders')
    when 'bill' then (public.has_permission(p_workspace_id, 'managePurchases')
                      or public.has_permission(p_workspace_id, 'viewFinances'))
                     and public.feature_effective(p_workspace_id, 'purchases')
    when 'payment' then (public.has_permission(p_workspace_id, 'viewFinances')
                         or public.has_permission(p_workspace_id, 'recordOutgoingPayments'))
                        and public.feature_effective(p_workspace_id, 'purchases')
    else false
  end;
$function$
