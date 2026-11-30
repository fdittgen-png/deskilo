-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_denominations_total(p_denominations jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  e record;
  v_total bigint := 0;
begin
  if coalesce(jsonb_typeof(p_denominations), '') <> 'object' then
    return null;
  end if;
  for e in select key, value from jsonb_each(p_denominations) loop
    if e.key !~ '^[1-9][0-9]{0,8}$' or jsonb_typeof(e.value) <> 'number' or (e.value #>> '{}') !~ '^[0-9]{1,6}$' then
      return null;
    end if;
    v_total := v_total + e.key::bigint * (e.value #>> '{}')::bigint;
  end loop;
  return v_total;
end;
$function$
