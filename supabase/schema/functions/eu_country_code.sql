CREATE OR REPLACE FUNCTION public.eu_country_code(p_code text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(
    (select t.value ->> 'alias_of'
       from public.tax_reference t
      where t.domain = 'eu_member' and t.key = 'alias'
        and t.country = upper(btrim(coalesce(p_code, '')))
        and t.valid_from <= current_date
        and (t.valid_to is null or t.valid_to > current_date)
      limit 1),
    upper(btrim(coalesce(p_code, ''))));
$function$
