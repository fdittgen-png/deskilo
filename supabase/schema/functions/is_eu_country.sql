CREATE OR REPLACE FUNCTION public.is_eu_country(p_code text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.tax_reference t
     where t.domain = 'eu_member' and t.key = 'member'
       and t.country = public.eu_country_code(p_code)
       and t.valid_from <= current_date
       and (t.valid_to is null or t.valid_to > current_date));
$function$
