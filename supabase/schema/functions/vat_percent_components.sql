CREATE OR REPLACE FUNCTION public.vat_percent_components(p_country text, p_percent numeric)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.value -> 'components'
    from public.tax_reference t
   where t.domain = 'rate_component'
     and t.country = upper(btrim(coalesce(p_country, '')))
     and (t.value ->> 'percent')::numeric = p_percent
     and t.valid_from <= current_date
     and (t.valid_to is null or t.valid_to > current_date)
   order by t.valid_from desc
   limit 1;
$function$
