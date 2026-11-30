-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.qrr_check_digit(p_body text)
 RETURNS integer
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_table constant int[] := array[0, 9, 4, 6, 8, 2, 7, 1, 3, 5];
  v_carry int := 0;
  i int;
begin
  if p_body !~ '^[0-9]+$' then
    raise exception 'a QR reference body is digits only';
  end if;
  for i in 1 .. length(p_body) loop
    v_carry := v_table[((v_carry + substr(p_body, i, 1)::int) % 10) + 1];
  end loop;
  return (10 - v_carry) % 10;
end;
$function$
