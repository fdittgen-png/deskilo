CREATE OR REPLACE FUNCTION public.stock_tag_kind(p_code text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select case when length(p_code) >= 24 then 'epc' else 'uid' end;
$function$
