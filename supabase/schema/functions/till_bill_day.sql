-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_bill_day(e counter_cash_entries)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (coalesce(e.happened_at, e.created_datetime) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date from public.workspaces w where w.id = e.workspace_id;
$function$
