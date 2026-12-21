-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_pass_renewed(p_e session_entitlements)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_entitlements o
                  where o.workspace_id = p_e.workspace_id and o.member_id = p_e.member_id
                    and o.product_id = p_e.product_id and o.id <> p_e.id and o.state in ('pending', 'active')
                    and coalesce(o.sessions_left, 1) > 0
                    and (o.valid_until is null or o.valid_until > p_e.valid_until))
      or exists (select 1 from public.session_subscription_periods p
                   join public.session_subscriptions s on s.workspace_id = p.workspace_id and s.id = p.subscription_id
                  where p.workspace_id = p_e.workspace_id and p.entitlement_id = p_e.id
                    and s.state = 'active' and (s.end_date is null or s.end_date > p_e.valid_until))
$function$
