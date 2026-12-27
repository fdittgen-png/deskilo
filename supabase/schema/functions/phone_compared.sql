-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.phone_compared(p_phone text, p_country text)
 RETURNS text
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  -- "+33 (0)6 12" writes the zero of the national form as well
  v_raw text := btrim(replace(coalesce(p_phone, ''), '(0)', ''));
  v_digits text := regexp_replace(v_raw, '[^0-9]', '', 'g');
  v_country text := upper(btrim(coalesce(p_country, '')));
  v_dial text := public.country_calling_codes() ->> v_country;
  v_code text := split_part(v_dial, ':', 1);
  v_trunk text := coalesce(nullif(split_part(v_dial, ':', 2), ''), '0');
  v_whole text;
begin
  if length(v_digits) < 6 then return null; end if;
  if v_raw like '+%' then
    v_whole := v_digits;
  elsif v_digits like '00%' then
    v_whole := substr(v_digits, 3);
  elsif v_code = '1' and v_digits like '011%' and length(v_digits) > 11 then
    v_whole := substr(v_digits, 4);
  elsif v_code is null then
    return v_digits;
  elsif v_digits not like '0%' and length(v_digits) >= 11 and starts_with(v_digits, v_code) then
    -- the international form with its plus left out
    v_whole := v_digits;
  else
    -- without what the national form begins with; an 8 is that only before a whole number of ten digits
    v_whole := v_code || case
      when starts_with(v_digits, v_trunk) and (v_trunk like '0%' or length(v_digits) = 11) then substr(v_digits, 1 + length(v_trunk))
      else v_digits end;
  end if;
  -- no number of the world is longer than fifteen digits
  if length(v_whole) not between 8 and 15 then return v_digits; end if;
  return '+' || v_whole;
end;
$function$
