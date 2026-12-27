-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.book_file_last_day(p_file book_exports)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select least(p_file.period_to, (p_file.exported_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
    from public.workspaces w where w.id = p_file.workspace_id
$function$
