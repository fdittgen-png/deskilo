-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.sales_list_query_check(p_query jsonb, p_words jsonb)
 RETURNS void
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_key text;
  v_value jsonb;
  v_ok boolean;
begin
  if jsonb_typeof(p_query) is distinct from 'object' then
    raise exception 'a list is asked by an object of filters' using errcode = 'DKQ06', detail = 'query';
  end if;
  for v_key, v_value in select e.key, e.value from jsonb_each(p_query) e loop
    if p_words -> v_key = '"id"'::jsonb then
      v_ok := jsonb_typeof(v_value) = 'string' and (v_value #>> '{}') ~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$';
    elsif p_words ? v_key then
      v_ok := jsonb_typeof(v_value) = 'string' and (p_words -> v_key) @> jsonb_build_array(v_value);
    elsif v_key = 'customer_ids' then
      v_ok := jsonb_typeof(v_value) = 'array' and not exists (
        select 1 from jsonb_array_elements(v_value) x
         where jsonb_typeof(x) <> 'string' or (x #>> '{}') !~* '^[0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}$');
    elsif v_key = 'text' then
      v_ok := jsonb_typeof(v_value) = 'string';
    elsif v_key = 'descending' then
      v_ok := jsonb_typeof(v_value) = 'boolean';
    else
      v_ok := false;
    end if;
    -- a key given as null asks for nothing, as one left out; a key nobody knows is refused even then
    if v_value = 'null'::jsonb and (p_words ? v_key or v_key in ('customer_ids', 'text', 'descending')) then
      v_ok := true;
    end if;
    if not v_ok then
      raise exception 'this list has no such filter or order' using errcode = 'DKQ06', detail = v_key;
    end if;
  end loop;
end;
$function$
