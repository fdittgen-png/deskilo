CREATE OR REPLACE FUNCTION public.payment_open_lifetime_paypal()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '3 hours';
$function$
