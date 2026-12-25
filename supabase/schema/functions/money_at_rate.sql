-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.money_at_rate(p_amount_cents bigint, p_from text, p_to text, p_rate numeric)
 RETURNS bigint
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  -- asked first, because the smaller of nothing and a number is that number
  select case when p_amount_cents is not null and p_rate is not null then
    least(round(p_amount_cents * p_rate
                * power(10::numeric, public.currency_minor_digits(p_to) - public.currency_minor_digits(p_from))),
          9223372036854775807)::bigint end;
$function$
