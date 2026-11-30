CREATE OR REPLACE FUNCTION public.federation_retention_interval()
 RETURNS interval
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select make_interval(secs => (greatest(
    (public.setting_value(null, 'federation.retention_hours') #>> '{}')::int * 3600,
    (select d.max_value from public.setting_definitions d
      where d.key = 'identity.status_assertion_lifetime_seconds')
    + 2 * (select d.max_value from public.setting_definitions d
            where d.key = 'identity.clock_skew_seconds')))::double precision);
$function$
