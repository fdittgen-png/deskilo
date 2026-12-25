-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.column_start_value(p_table regclass, p_column text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_expression text;
  v_value jsonb;
begin
  select pg_get_expr(d.adbin, d.adrelid) into v_expression
    from pg_attribute a join pg_attrdef d on d.adrelid = a.attrelid and d.adnum = a.attnum
   where a.attrelid = p_table and a.attname = p_column and not a.attisdropped;
  if v_expression is null then return null; end if;
  execute 'select to_jsonb(' || v_expression || ')' into v_value;
  return v_value;
end;
$function$
