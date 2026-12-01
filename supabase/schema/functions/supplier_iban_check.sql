-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.supplier_iban_check(p_iban text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v text := upper(regexp_replace(coalesce(p_iban, ''), '\s', '', 'g'));
  r text;
  rem int := 0;
  c text;
  i int;
begin
  if v = '' then return 'empty'; end if;
  if v !~ '^[A-Z]{2}[0-9]{2}[A-Z0-9]{11,30}$' then return 'format'; end if;
  r := substr(v, 5) || substr(v, 1, 4);
  for i in 1 .. length(r) loop
    c := substr(r, i, 1);
    if c ~ '[0-9]' then
      rem := (rem * 10 + c::int) % 97;
    else
      rem := (rem * 100 + (ascii(c) - 55)) % 97;
    end if;
  end loop;
  return case when rem = 1 then 'valid' else 'checksum' end;
end;
$function$
