CREATE OR REPLACE FUNCTION public.document_language_chosen(p_country text, p_on date)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select count(*) > 1
                     from jsonb_array_elements_text(public.document_language_facts(p_country, p_on) -> 'languages') l
                    where public.document_language_supported(l)), false);
$function$
