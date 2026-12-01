-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_till_cash_values(p_till counter_tills)
 RETURNS bigint[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  select coalesce(array_agg(distinct d.value_minor order by d.value_minor desc), '{}')
    from public.cash_denominations d
    join public.workspaces w on w.id = p_till.workspace_id and d.currency = w.currency_code
   where d.withdrawn_on is null and (p_till.denominations is null or d.value_minor = any (p_till.denominations))
$function$
