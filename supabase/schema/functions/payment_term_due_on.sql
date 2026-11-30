-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_term_due_on(p_day date, p_days integer, p_end_of_month boolean)
 RETURNS date
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO ''
AS $function$
  select case when p_end_of_month
              then (date_trunc('month', p_day + p_days) + make_interval(months => 1))::date - 1
              else p_day + p_days end;
$function$
