-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.records_join_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.command_actor(p_workspace, 'manageMembers', null, 'joining records needs the right to manage members and customers');
  perform public.command_actor(p_workspace, 'manageBillingCustomers', null, 'joining records needs the right to manage members and customers');
  perform public.require_feature(p_workspace, 'billingCustomers');
end;
$function$
