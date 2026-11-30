CREATE OR REPLACE FUNCTION public.payment_open_lifetime_mollie()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '2 hours';
$function$
