CREATE OR REPLACE FUNCTION public.payment_open_lifetime(p_provider text)
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case p_provider
    when 'stripe' then public.payment_open_lifetime_stripe()
    when 'mollie' then public.payment_open_lifetime_mollie()
    when 'wero' then public.payment_open_lifetime_mollie()
    when 'paypal' then public.payment_open_lifetime_paypal()
  end;
$function$
