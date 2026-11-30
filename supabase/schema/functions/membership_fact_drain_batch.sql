CREATE OR REPLACE FUNCTION public.membership_fact_drain_batch()
 RETURNS integer
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select (public.setting_value(null, 'federation.fact_drain_batch') #>> '{}')::int;
$function$
