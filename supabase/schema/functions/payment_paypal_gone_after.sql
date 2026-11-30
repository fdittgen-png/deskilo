CREATE OR REPLACE FUNCTION public.payment_paypal_gone_after()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '96 hours';
$function$
