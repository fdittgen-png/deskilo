CREATE OR REPLACE FUNCTION public.document_language_supported(p_language text)
 RETURNS boolean
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select coalesce(p_language, '') in ('en', 'fr', 'de', 'es', 'it');
$function$
