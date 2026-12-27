-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.interworkspace_switched_on()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if public.feature_effective_in(old.feature_flags, 'interWorkspaceOrders') is not true and public.feature_effective(new.id, 'interWorkspaceOrders') then
    perform public.interworkspace_tell_shipment(o.id) from public.interworkspace_orders o
     where o.state = 'linked' and new.id in (o.workspace_id, o.buyer_workspace_id);
  end if;
  return null;
end;
$function$
