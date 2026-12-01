-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_bits_value(p_bits bit varying)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v numeric := 0;
  i int;
begin
  for i in 1 .. length(p_bits) loop
    v := v * 2 + case when substring(p_bits from i for 1) = B'1' then 1 else 0 end;
  end loop;
  return v;
end;
$function$
