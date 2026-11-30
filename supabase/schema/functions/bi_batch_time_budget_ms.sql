-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bi_batch_time_budget_ms(p_workspace_id uuid)
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when public.is_member_of(p_workspace_id)
              then coalesce((public.setting_value(p_workspace_id, 'bi.batch_time_budget_ms') #>> '{}')::int, 4000)
              else 4000 end;
$function$
