-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_resend_window()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '23 hours';
$function$

CREATE OR REPLACE FUNCTION public.payment_resend_window(p_provider text)
 RETURNS interval
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when p_provider in ('stripe', 'paypal', 'mollie', 'wero')
    then make_interval(mins => (public.setting_value(null,
      'payments.resend_window_' || case p_provider when 'wero' then 'mollie' else p_provider end
      || '_minutes') #>> '{}')::int)
    else interval '0' end;
$function$
