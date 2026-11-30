-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_operation_state(p_workspace_id uuid, p_operation text)
 RETURNS text
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_row public.counter_country_operations;
begin
  v_row := public.counter_operation_row(p_workspace_id, p_operation);
  if v_row.id is null then return 'no_row'; end if;
  if v_row.outcome <> 'supported' then return 'unavailable'; end if;
  if not (v_row.adapter = any (public.counter_adapters())) then return 'adapter_missing'; end if;
  return 'supported';
end;
$function$
