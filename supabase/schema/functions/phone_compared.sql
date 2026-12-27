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
  v_code text := public.country_calling_codes() ->> v_country;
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
    v_whole := v_code || case
      -- Italy keeps the zero of the national form
      when v_country in ('IT', 'SM', 'VA') then v_digits
      when v_country = 'HU' and v_digits like '06%' then substr(v_digits, 3)
      when v_country in ('RU', 'KZ', 'BY') and v_digits like '8%' and length(v_digits) = 11 then substr(v_digits, 2)
      when v_digits like '0%' then substr(v_digits, 2)
      else v_digits end;
  end if;
  -- no number of the world is longer than fifteen digits
  if length(v_whole) not between 8 and 15 then return v_digits; end if;
  return '+' || v_whole;
end;
$function$
