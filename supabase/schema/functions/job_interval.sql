-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.job_interval(p_schedule text)
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case
    when p_schedule = '* * * * *' then make_interval(mins => 1)
    when p_schedule ~ '^\*/[1-9][0-9]? \* \* \* \*$' then make_interval(mins => substring(p_schedule from '^\*/([0-9]+)')::integer)
    when p_schedule ~ '^[0-9]{1,2} \* \* \* \*$' then make_interval(hours => 1)
    when p_schedule ~ '^\* [0-9]{1,2}-[0-9]{1,2} \* \* \*$' then make_interval(days => 1)
    when p_schedule ~ '^[0-9]{1,2} [0-9]{1,2} \* \* \*$' then make_interval(days => 1) end
$function$
