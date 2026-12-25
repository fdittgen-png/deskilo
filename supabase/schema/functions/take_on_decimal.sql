-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.take_on_decimal(p_text text, p_field text, p_decimals integer)
 RETURNS numeric
 LANGUAGE plpgsql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
declare
  v_text text := btrim(coalesce(p_text, ''));
begin
  if v_text = '' then return null; end if;
  if v_text !~ '^[0-9]{1,12}(\.[0-9]+)?$' or char_length(split_part(v_text, '.', 2)) > p_decimals then
    perform public.refuse('DKG11', jsonb_build_object('field', p_field, 'reason', 'malformed'),
      format('the %s is a number with a point and at most %s decimals', p_field, p_decimals));
  end if;
  return v_text::numeric;
end;
$function$
