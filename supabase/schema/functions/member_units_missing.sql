-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_units_missing(p_member_id uuid, p_at timestamp with time zone)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select greatest(0, q.used_units - q.included_units - q.extended_units
                     - public.member_credit_uses_in_period(p_member_id, q.period_start, q.period_end))
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
    cross join lateral public.member_month_units(m.id, to_char(p_at at time zone w.timezone, 'YYYY-MM')) q
   where m.id = p_member_id
$function$
