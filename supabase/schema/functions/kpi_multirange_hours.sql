CREATE OR REPLACE FUNCTION public.kpi_multirange_hours(p tstzmultirange)
 RETURNS numeric
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(sum(extract(epoch from upper(r) - lower(r))), 0) / 3600
    from unnest(p) r;
$function$
