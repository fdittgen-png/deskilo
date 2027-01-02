-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_waits(p_subscription uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_subscription_periods p
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'pending' and not public.session_month_renewed(e.id))
$function$
