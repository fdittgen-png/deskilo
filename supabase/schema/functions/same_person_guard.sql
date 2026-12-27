-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.same_person_guard(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_off text;
  v_way record;
begin
  if auth.uid() is not null and not public.mcp_is_delegated() then
    for v_way in
      select * from (values
        (1, 'billingCustomers', public.has_permission(p_workspace, 'manageBillingCustomers')),
        (2, 'managedProfiles', public.has_permission(p_workspace, 'manageMembers')),
        (3, 'sessions', public.session_books_for_anyone(p_workspace) or public.has_permission(p_workspace, 'checkInSessions')
                        or public.has_permission(p_workspace, 'bookOwnAppointments')),
        (4, 'supplyExpenses', public.has_permission(p_workspace, 'manageBilling')
                              or public.has_permission(p_workspace, 'managePurchases')),
        (5, 'purchases', public.has_permission(p_workspace, 'manageBilling')
                         or public.has_permission(p_workspace, 'managePurchases'))) w(place, feature, allowed)
       order by place
    loop
      continue when not coalesce(v_way.allowed, false);
      if public.feature_effective(p_workspace, v_way.feature) then return; end if;
      v_off := coalesce(v_off, v_way.feature);
    end loop;
    -- they have a right, and what it is for is switched off
    if v_off is not null then perform public.require_feature(p_workspace, v_off); end if;
  end if;
  perform public.refuse('DKN01', null, 'asking who is here needs the right to make one of these records');
end;
$function$
