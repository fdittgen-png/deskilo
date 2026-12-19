-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.scor_reference_of(p_text text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  -- Only ASCII letters and digits are kept, as in Dart: `ß` is dropped by both.
  v_body text := regexp_replace(upper(coalesce(p_text, '')), '[^A-Z0-9]', '', 'g');
  v_all text;
  v_rest int := 0;
  v_code int;
  v_value int;
  i int;
begin
  if v_body = '' or length(v_body) > 21 then
    return null;
  end if;
  v_all := v_body || 'RF00';
  for i in 1 .. length(v_all) loop
    v_code := ascii(substr(v_all, i, 1));
    v_value := case when v_code >= 65 then v_code - 55 else v_code - 48 end;
    v_rest := (case when v_value > 9 then v_rest * 100 + v_value else v_rest * 10 + v_value end) % 97;
  end loop;
  return 'RF' || lpad((98 - v_rest)::text, 2, '0') || v_body;
end;
$function$
