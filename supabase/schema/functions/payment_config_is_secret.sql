CREATE OR REPLACE FUNCTION public.payment_config_is_secret(p_key text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select p_key not in ('return_url', 'env');
$function$
