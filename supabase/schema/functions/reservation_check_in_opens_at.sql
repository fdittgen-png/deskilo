-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_check_in_opens_at(p_workspace uuid, p_starts_at timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when w.booking_rules ->> 'granularity' in ('half_day', 'full_day', 'hours')
              then least(date_trunc('day', p_starts_at at time zone w.timezone) at time zone w.timezone, x.early) else x.early end
    from public.workspaces w
   cross join lateral (select p_starts_at - greatest(
           make_interval(mins => (public.setting_value(p_workspace, 'booking.check_in_leeway_minutes') #>> '{}')::int),
           case when w.booking_rules ->> 'granularity' in ('minutes_5', 'minutes_15', 'minutes_30', 'minutes_60')
                then make_interval(mins => split_part(w.booking_rules ->> 'granularity', '_', 2)::int) else make_interval() end) as early) x
   where w.id = p_workspace
$function$
