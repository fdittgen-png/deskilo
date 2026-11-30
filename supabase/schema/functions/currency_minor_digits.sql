-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.currency_minor_digits(p_currency text)
 RETURNS integer
 LANGUAGE plpgsql
 STABLE
 SET search_path TO 'public'
AS $function$
declare
  v_digits integer;
begin
  select c.minor_digits into v_digits from public.currency_reference c where c.code = upper(btrim(coalesce(p_currency, '')));
  if v_digits is null then
    perform public.refuse('DKL02', jsonb_build_object('reason', 'currency', 'currency', p_currency),
      'a currency the reference does not hold');
  end if;
  return v_digits;
end
$function$
