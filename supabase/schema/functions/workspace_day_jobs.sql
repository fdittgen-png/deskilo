-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_day_jobs()
 RETURNS TABLE(job text, place integer, at_utc time without time zone)
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select j.job, (row_number() over (order by j.at_utc, j.job))::integer, j.at_utc
    from (select s.job, make_time(split_part(s.schedule, ' ', 2)::integer, split_part(s.schedule, ' ', 1)::integer, 0) as at_utc
            from public.scheduled_jobs() s
           where s.job in ('deskilo-payment-reminders', 'deskilo-expense-schedules', 'deskilo-member-terms', 'deskilo-billing-invoices')) j
   order by 2
$function$
