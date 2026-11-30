CREATE OR REPLACE FUNCTION public.sales_tax_zip(p_postal text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select left(regexp_replace(coalesce(p_postal, ''), '[^0-9]', '', 'g'), 5);
$function$
