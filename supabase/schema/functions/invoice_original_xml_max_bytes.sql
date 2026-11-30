CREATE OR REPLACE FUNCTION public.invoice_original_xml_max_bytes()
 RETURNS integer
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select 512 * 1024
$function$
