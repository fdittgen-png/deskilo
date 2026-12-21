-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.country_values_audit()
 RETURNS TABLE(table_name text, column_name text, non_conforming bigint)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_check record;
begin
  if not public.is_instance_operator() and coalesce(auth.jwt() ->> 'role', '') <> 'service_role' then
    perform public.refuse('DKN01', null, 'only the operator of this installation reads the country audit');
  end if;
  for v_check in
    select c.relname::text as tbl, a.attname::text as col, pg_get_expr(k.conbin, k.conrelid) as rule
      from pg_constraint k
      join pg_class c on c.oid = k.conrelid
      join pg_namespace n on n.oid = c.relnamespace and n.nspname = 'public'
      join pg_attribute a on a.attrelid = c.oid and a.attnum = k.conkey[1]
     where k.contype = 'c' and cardinality(k.conkey) = 1
       and pg_get_expr(k.conbin, k.conrelid) ~ '\mcountry_codes?_ok\('
     order by 1, 2
  loop
    table_name := v_check.tbl;
    column_name := v_check.col;
    -- a check refuses a row only when its expression is false: null passes, as it does on a write
    execute format('select count(*) from public.%I where (%s) is false', v_check.tbl, v_check.rule)
      into non_conforming;
    return next;
  end loop;
end;
$function$
