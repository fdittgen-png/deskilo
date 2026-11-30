CREATE OR REPLACE FUNCTION public.counter_adapters()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select array['counter_receipt_v1']
$function$
