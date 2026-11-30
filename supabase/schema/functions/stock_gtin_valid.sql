-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.stock_gtin_valid(p_code text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_n int := char_length(p_code);
  v_sum int := 0;
  i int;
begin
  if p_code !~ '^[0-9]+$' or v_n not in (8, 12, 13, 14) then return false; end if;
  for i in 1 .. v_n - 1 loop
    v_sum := v_sum + substr(p_code, v_n - i, 1)::int * case when i % 2 = 1 then 3 else 1 end;
  end loop;
  return (10 - v_sum % 10) % 10 = substr(p_code, v_n, 1)::int;
end;
$function$
