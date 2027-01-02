-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_undone(p_subscription uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_subscription_periods p
                   join public.session_withdrawal_notices n on n.entitlement_id = p.entitlement_id
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'revoked')
      or exists (select 1 from public.session_subscription_periods p
                   join public.session_entitlements e on e.id = p.entitlement_id
                  where p.subscription_id = p_subscription and e.state = 'revoked' and not public.session_month_renewed(e.id)
                    and not exists (select 1 from public.invoice_paid_answer(p.invoice_id) a where a.whole or a.given_up))
      or (exists (select 1 from public.session_subscription_periods p where p.subscription_id = p_subscription)
          and not exists (select 1 from public.session_subscription_periods p
                            join public.session_entitlements e on e.id = p.entitlement_id
                           where p.subscription_id = p_subscription and e.state <> 'revoked'))
$function$
