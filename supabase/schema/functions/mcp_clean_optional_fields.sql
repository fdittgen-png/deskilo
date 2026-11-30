-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_clean_optional_fields(p_fields text[])
 RETURNS text[]
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_field text;
  v_clean text[];
begin
  select coalesce(array_agg(distinct f order by f), '{}') into v_clean from unnest(coalesce(p_fields, '{}')) f;
  foreach v_field in array v_clean loop
    if v_field is null or not (v_field = any (public.mcp_optional_field_names())) then
      raise exception 'unknown optional field %', coalesce(v_field, 'null');
    end if;
  end loop;
  return v_clean;
end;
$function$
