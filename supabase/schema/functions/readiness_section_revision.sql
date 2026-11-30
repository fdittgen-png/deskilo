CREATE OR REPLACE FUNCTION public.readiness_section_revision(p_section jsonb)
 RETURNS text
 LANGUAGE sql
 IMMUTABLE
 SET search_path TO 'public'
AS $function$
  select md5(coalesce(p_section->>'state', '') || coalesce(p_section->>'reason', '')
             || coalesce(p_section->>'count', ''));
$function$
