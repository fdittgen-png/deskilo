-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.same_person_reads(p_workspace uuid, p_list text DEFAULT NULL::text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object(
    'people', p_list is null, 'detail', p_list is null,
    'customers', p_list is distinct from 'suppliers' and public.billing_customers_readable(p_workspace),
    'contacts', p_list is null and public.billing_customers_readable(p_workspace) and public.feature_effective(p_workspace, 'salesOrders'),
    'personal', p_list is null and public.has_permission(p_workspace, 'viewPersonalData'),
    'members', p_list is null and public.has_permission(p_workspace, 'manageMembers'),
    'services', p_list is null and public.has_permission(p_workspace, 'manageServices'),
    'suppliers', p_list is distinct from 'customers'
      and p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling', 'managePurchases'])),
    'supplier_contacts', p_list is null and p_workspace in (select public.workspaces_permitting(array['viewFinances', 'manageBilling'])));
$function$
