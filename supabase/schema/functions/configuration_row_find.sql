-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_row_find(p_workspace_id uuid, p_table text, p_key text)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_id uuid;
begin
  if p_key is null or not exists (select 1 from jsonb_array_elements(public.configuration_row_spec()) e where e.value->>'table' = p_table) then return null; end if;
  execute format('select t.id from public.configuration_row_origins o join public.%I t on t.id = o.row_id and t.workspace_id = o.workspace_id
    where o.workspace_id = $1 and o.row_table = %L and o.row_key = $2', p_table, p_table) into v_id using p_workspace_id, p_key;
  if v_id is null then
    execute format('select t.id from public.%I t where t.workspace_id = $1 and public.configuration_row_key(%L, $1, t.id) = $2', p_table, p_table)
      into v_id using p_workspace_id, p_key;
  end if;
  return v_id;
end;
$function$
