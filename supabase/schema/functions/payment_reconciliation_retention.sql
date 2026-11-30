CREATE OR REPLACE FUNCTION public.payment_reconciliation_retention()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '120 days';
$function$
