CREATE OR REPLACE FUNCTION public.issuing_gate_of(p_country text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select t.value
    from public.tax_reference t
   where t.domain = 'issuing_gate' and t.key = 'gate'
     and t.country = public.eu_country_code(p_country)
     and t.valid_from <= current_date
     and (t.valid_to is null or t.valid_to > current_date)
   limit 1;
$function$
