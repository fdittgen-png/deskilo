-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_month_renewed(p_entitlement uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_subscription_periods me
                   join public.session_subscription_periods p on p.subscription_id = me.subscription_id and p.period < me.period
                  where me.entitlement_id = p_entitlement)
$function$
