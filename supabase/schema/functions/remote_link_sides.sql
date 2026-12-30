-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_sides(p_workspace_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select array(select s.side from (values ('buyer', 'managePurchases'), ('seller', 'manageBillingCustomers')) s(side, right_key)
                where public.is_member_of(p_workspace_id) and public.has_permission(p_workspace_id, s.right_key))
$function$
