-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_book_day(p_workspace_id uuid, p_day date, p_final_at timestamp with time zone, p_tz text)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with shut as (
    select bp.period_from, bp.period_to from public.book_periods bp
     where bp.workspace_id = p_workspace_id and bp.reopened_at is null and bp.closed_at < p_final_at
  ), late as (select greatest((p_final_at at time zone p_tz)::date, p_day) as day)
  select case when not exists (select 1 from shut where p_day between period_from and period_to) then p_day
              else coalesce((select max(s.period_to) + 1 from shut s where late.day between s.period_from and s.period_to), late.day) end
    from late;
$function$
