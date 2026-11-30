-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_gtin_check_digit(p_body text)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_sum int := 0;
  i int;
  n int := length(p_body);
begin
  for i in 1 .. n loop
    v_sum := v_sum + substring(p_body from i for 1)::int * case when (n - i) % 2 = 0 then 3 else 1 end;
  end loop;
  return (10 - v_sum % 10) % 10;
end;
$function$
