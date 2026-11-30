-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_read_after(p_provider text)
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_provider
    when 'stripe' then public.payment_read_after_stripe()
    when 'mollie' then public.payment_read_after_mollie()
    when 'wero' then public.payment_read_after_mollie()
    when 'paypal' then public.payment_read_after_paypal()
  end;
$function$
