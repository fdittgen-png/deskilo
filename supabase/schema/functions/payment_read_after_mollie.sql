CREATE OR REPLACE FUNCTION public.payment_read_after_mollie()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '30 minutes';
$function$
