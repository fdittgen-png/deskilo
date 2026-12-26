-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_sale_day(p_workspace_id uuid)
 RETURNS date
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(case when current_setting('deskilo.counter_offline_sync', true) = 'on'
                       then nullif(current_setting('deskilo.counter_offline_day', true), '')::date end,
                  public.workspace_today(p_workspace_id))
$function$
