CREATE OR REPLACE FUNCTION public.invoice_original_orphan_age()
 RETURNS interval
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select interval '1 day';
$function$
