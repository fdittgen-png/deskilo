CREATE OR REPLACE FUNCTION public.federation_answer_wait()
 RETURNS interval
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select make_interval(secs =>
    (public.setting_value(null, 'federation.answer_wait_seconds') #>> '{}')::int);
$function$
