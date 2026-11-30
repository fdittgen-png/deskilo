-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_count_refusal(p_till counter_tills, p_counted jsonb, p_stored jsonb)
 RETURNS bigint
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_values bigint[] := public.counter_till_cash_values(p_till);
  e record;
begin
  if p_counted is null or jsonb_typeof(p_counted) <> 'object' or cardinality(v_values) = 0 then return null; end if;
  for e in select key from jsonb_each(p_counted) loop
    if e.key ~ '^[1-9][0-9]{0,17}$' and not (e.key::bigint = any (v_values))
       and not (coalesce(p_stored, '{}'::jsonb) ? e.key) then
      return e.key::bigint;
    end if;
  end loop;
  return null;
end;
$function$
