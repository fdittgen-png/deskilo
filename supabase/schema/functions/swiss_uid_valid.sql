-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.swiss_uid_valid(p_uid text, p_require_suffix boolean DEFAULT true)
 RETURNS boolean
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_id text := upper(regexp_replace(coalesce(p_uid, ''), '[\s.\-]', '', 'g'));
  v_m text[];
  v_sum int := 0;
  v_check int;
  i int;
  w int[] := array[5, 4, 3, 2, 7, 6, 5, 4];
begin
  v_m := regexp_match(v_id, '^CHE(\d{9})(MWST|TVA|IVA)?$');
  if v_m is null or (p_require_suffix and v_m[2] is null) then
    return false;
  end if;
  for i in 1..8 loop
    v_sum := v_sum + substr(v_m[1], i, 1)::int * w[i];
  end loop;
  v_check := 11 - v_sum % 11;
  if v_check = 10 then return false; end if;
  if v_check = 11 then v_check := 0; end if;
  return v_check = substr(v_m[1], 9, 1)::int;
end;
$function$
