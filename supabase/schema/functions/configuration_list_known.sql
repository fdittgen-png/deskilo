-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.configuration_list_known(p_workspace_id uuid, p_spec jsonb, p_arriving jsonb, p_row jsonb, p_taken uuid[])
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_data jsonb; v_table text := p_spec->>'table';
begin
  if p_spec ? 'coded' and coalesce((p_arriving->>'built_in')::boolean, false) then
    execute format('select to_jsonb(t) from public.%I t where t.workspace_id = $1 and t.built_in and t.code = $2', v_table) into v_data using p_workspace_id, p_arriving->>'code';
    return case when v_data is not null then jsonb_build_object('id', v_data->'id', 'given', true, 'own', public.configuration_list_own(v_table, v_data)) end;
  elsif p_spec ? 'match' then
    return jsonb_build_object('id', public.configuration_list_match(p_workspace_id, p_spec, p_row, p_taken, null), 'given', false, 'own', false);
  end if;
  return null;
end;
$function$
