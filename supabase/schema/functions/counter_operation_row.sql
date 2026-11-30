-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_operation_row(p_workspace_id uuid, p_operation text)
 RETURNS counter_country_operations
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_country text;
  v_regime text;
  v_row public.counter_country_operations;
begin
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_regime := coalesce(public.setting_value(p_workspace_id, 'counter.fiscal_obligation') #>> '{}', 'register_required');
  select * into v_row from public.counter_country_operations o
   where o.country_code = v_country and o.operation = p_operation and o.regime = v_regime;
  return v_row;
end;
$function$
