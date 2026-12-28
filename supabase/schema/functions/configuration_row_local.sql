-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_local(p_workspace_id uuid, p_table text, p_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_data jsonb;
begin
  if not exists (select 1 from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then return null; end if;
  execute format('select to_jsonb(t) from public.%I t where t.workspace_id = $1 and t.id = $2', p_table) into v_data using p_workspace_id, p_id;
  return case when v_data is not null then public.configuration_row_out(p_workspace_id, p_table, v_data) end;
end;
$function$
