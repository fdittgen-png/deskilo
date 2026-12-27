-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.former_member_customer_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.billing_manage_guard(p_workspace);
  if not public.has_permission(p_workspace, 'manageMembers') then
    raise exception 'a member who leaves is kept as a customer by whoever manages the members too' using errcode = 'DKN01';
  end if;
  perform public.require_feature(p_workspace, 'billingCustomers');
end
$function$
