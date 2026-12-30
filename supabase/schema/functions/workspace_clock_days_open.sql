-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_days_open(p_clock workspace_clocks)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_clock.chosen_at is null then 0
    when not p_clock.arrived then greatest((p_clock.chosen_at at time zone z)::date - (p_clock.stands_at at time zone z)::date, 0)
    when p_clock.runs then greatest(((p_clock.stands_at + (clock_timestamp() - p_clock.moved_at)) at time zone z)::date - (p_clock.stands_at at time zone z)::date, 0)
    else 0 end
    from (select public.workspace_zone(p_clock.workspace_id)) t(z)
$function$
