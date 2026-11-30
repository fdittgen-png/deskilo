CREATE OR REPLACE FUNCTION public.payment_reconcile_backoff(p_checks integer)
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select least(interval '30 minutes' * power(2, least(greatest(coalesce(p_checks, 0) - 1, 0), 16)),
               interval '24 hours');
$function$
