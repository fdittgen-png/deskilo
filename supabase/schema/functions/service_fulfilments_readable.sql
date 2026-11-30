-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.service_fulfilments_readable(p_workspace uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select auth.uid() is not null and not public.mcp_is_delegated()
     and public.feature_effective(p_workspace, 'serviceFulfilment') is true
     and (public.has_permission(p_workspace, 'issueInvoices')
          or public.has_permission(p_workspace, 'viewFinances'));
$function$
