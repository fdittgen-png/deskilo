-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_issuing_enabled(p_workspace_id uuid, p_kind text)
 RETURNS boolean
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select public.feature_operation_allowed(p_workspace_id, 'invoicing', 'accept_new')
     and (p_kind <> 'subscription' or public.feature_operation_allowed(
            p_workspace_id, 'subscriptionInvoices', 'accept_new'))
     and (p_kind <> 'usage' or public.feature_operation_allowed(
            p_workspace_id, 'usageInvoices', 'accept_new'));
$function$
