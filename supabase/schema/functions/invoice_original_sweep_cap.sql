CREATE OR REPLACE FUNCTION public.invoice_original_sweep_cap()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select 200;
$function$
