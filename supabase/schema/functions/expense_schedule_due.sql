-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.expense_schedule_due(p_anchor date, p_unit text, p_every integer, p_k integer)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select (p_anchor + case p_unit
    when 'day' then make_interval(days => p_k * p_every)
    when 'week' then make_interval(weeks => p_k * p_every)
    when 'month' then make_interval(months => p_k * p_every)
    else make_interval(years => p_k * p_every) end)::date;
$function$
