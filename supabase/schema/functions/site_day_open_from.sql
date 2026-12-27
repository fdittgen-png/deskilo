-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_day_open_from(p_workspace_id uuid, p_day date)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
  -- least() passes over an empty value, and no closed period has to stay empty
  select case when max(p.period_to) is not null then least(max(p.period_to) + 1, public.workspace_today(p_workspace_id)) end
    from public.book_periods p
   where p.workspace_id = p_workspace_id and p.reopened_at is null and p.period_to >= p_day
$function$
