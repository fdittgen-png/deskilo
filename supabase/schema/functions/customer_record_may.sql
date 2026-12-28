-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.customer_record_may(p_workspace_id uuid, p_subject uuid, p_owner text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(case p_owner
    when 'billing' then public.has_permission(p_workspace_id, 'manageBillingCustomers')
    when 'identity' then public.can_manage_managed_profile(p_subject)
    else false end, false);
$function$
