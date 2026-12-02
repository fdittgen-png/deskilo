-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_quantity_for_amount(p_unit_minor numeric, p_asked_minor bigint)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  d int;
  q numeric;
begin
  if p_unit_minor is null or p_unit_minor <= 0 or p_asked_minor is null or p_asked_minor <= 0 then
    return null;
  end if;
  for d in 0..6 loop
    q := round(p_asked_minor::numeric / p_unit_minor, d);
    if q > 0 and round(p_unit_minor * q) = p_asked_minor then
      return trim_scale(q)::text;
    end if;
  end loop;
  return case when q > 0 then trim_scale(q)::text end;
end;
$function$
