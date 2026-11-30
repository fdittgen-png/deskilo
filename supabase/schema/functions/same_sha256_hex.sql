-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.same_sha256_hex(p_a text, p_b text)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO ''
AS $function$
declare
  a bytea;
  b bytea;
  diff int := 0;
begin
  if p_a !~ '^[0-9a-f]{64}$' or p_b !~ '^[0-9a-f]{64}$' then
    return false;
  end if;
  a := decode(p_a, 'hex');
  b := decode(p_b, 'hex');
  for i in 0 .. 31 loop
    diff := diff | (get_byte(a, i) # get_byte(b, i));
  end loop;
  return diff = 0;
end;
$function$
