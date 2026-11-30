CREATE OR REPLACE FUNCTION public.start_space_inquiry(p_workspace uuid, p_body text)
 RETURNS uuid
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.start_space_inquiry_v1(p_workspace, p_body, null)
$function$
