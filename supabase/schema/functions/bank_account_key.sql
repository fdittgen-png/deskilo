CREATE OR REPLACE FUNCTION public.bank_account_key(p_name text)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select upper(regexp_replace(coalesce(p_name, ''), '\s+', '', 'g'));
$function$
