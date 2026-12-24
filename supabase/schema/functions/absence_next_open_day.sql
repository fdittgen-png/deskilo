-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_next_open_day(p_workspace_id uuid, p_day date)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((
    select d.day from public.workspaces w cross join lateral (select p_day + n as day from generate_series(1, 366) n) d
     where w.id = p_workspace_id
       and extract(isodow from d.day)::int in (select x::int from jsonb_array_elements_text(
             coalesce(w.booking_rules -> 'open_weekdays', '[1, 2, 3, 4, 5]'::jsonb)) x)
       and not exists (select 1 from public.closure_days c where c.workspace_id = w.id and c.day = d.day)
     order by d.day limit 1), p_day + 1)
$function$
