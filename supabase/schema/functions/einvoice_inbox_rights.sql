-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.einvoice_inbox_rights(p_workspace_id uuid, OUT files boolean, OUT linked boolean)
 RETURNS record
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select public.feature_effective(p_workspace_id, 'invoicing')
           and public.feature_effective(p_workspace_id, 'einvoiceCustomerDelivery')
           and public.has_permission(p_workspace_id, 'manageIntegrations')
           and public.has_permission(p_workspace_id, 'viewFinances'),
         public.feature_effective(p_workspace_id, 'purchases')
           and public.has_permission(p_workspace_id, 'approveExpenses')
           and public.has_permission(p_workspace_id, 'viewFinances');
$function$
