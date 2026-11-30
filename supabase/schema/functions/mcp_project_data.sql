-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_project_data(p_operation text, p_value jsonb)
 RETURNS jsonb
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select public.mcp_project_data(p_operation, p_value, '{}'::text[]);
$function$

CREATE OR REPLACE FUNCTION public.mcp_project_data(p_operation text, p_value jsonb, p_optional text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_spec jsonb := public.mcp_operation_catalogue()->'operations'->p_operation;
  v_allowed jsonb;
  v_out jsonb;
  v_key text;
  v_inner jsonb;
begin
  if p_value is null then
    return null;
  end if;
  v_allowed := coalesce(v_spec->'output', '[]'::jsonb)
    || coalesce((select jsonb_agg(f) from jsonb_array_elements_text(coalesce(v_spec->'optional', '[]'::jsonb)) f
                  where f = any (coalesce(p_optional, '{}'))), '[]'::jsonb);
  if jsonb_typeof(p_value) = 'array' then
    select coalesce(jsonb_agg(public.mcp_project_data(p_operation, e, p_optional) order by o), '[]'::jsonb)
      into v_out from jsonb_array_elements(p_value) with ordinality x(e, o);
    return v_out;
  elsif jsonb_typeof(p_value) <> 'object' then
    return p_value;
  end if;
  v_out := '{}'::jsonb;
  for v_key, v_inner in select key, value from jsonb_each(p_value) loop
    if v_allowed ? v_key then
      v_out := v_out || jsonb_build_object(v_key, public.mcp_project_data(p_operation, v_inner, p_optional));
    end if;
  end loop;
  return v_out;
end;
$function$
