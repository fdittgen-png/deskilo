-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_clock_refusal(p_workspace_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when w.environment is distinct from 'dev' then 'real'
    when not public.practises_alone(w.id) then 'was_real'
    when not public.feature_effective(w.id, 'systemDate') then 'switched_off'
    when exists (select 1 from public.counter_tse_connections t where t.workspace_id = w.id and t.environment = 'live') then 'live_tse'
  end from public.workspaces w where w.id = p_workspace_id
$function$
