-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.billing_periods_due(p_today date, p_advance_days integer, p_looked_through date)
 RETURNS SETOF text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select to_char(m.first, 'YYYY-MM')
    from (values (date_trunc('month', p_today)::date),
                 ((date_trunc('month', p_today) + make_interval(months => 1))::date)) m(first)
   where case when m.first > p_today then p_today >= m.first - p_advance_days
              else m.first - p_advance_days > p_looked_through end
   order by m.first
$function$
