-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.new_member_share(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((w.billing_rules -> 'new_member_defaults' ->> 'subscription_pct')::int,
                  case when public.feature_effective(w.id, 'placeBooking') then 100 else 0 end)
    from public.workspaces w where w.id = p_workspace_id;
$function$
