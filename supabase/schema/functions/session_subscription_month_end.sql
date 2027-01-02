-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_subscription_month_end(p_s session_subscriptions)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (date_trunc('month', greatest(public.workspace_today(p_s.workspace_id), p_s.start_date)) + make_interval(months => 1))::date - 1
$function$
