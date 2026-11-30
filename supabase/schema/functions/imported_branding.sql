CREATE OR REPLACE FUNCTION public.imported_branding(p_current jsonb, p_incoming jsonb, p_mode text)
 RETURNS jsonb
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case when p_mode = 'merge'
              then coalesce(p_current, '{}'::jsonb) || public.branding_clean(p_incoming, false)
              else public.branding_clean(p_incoming, false) end;
$function$
