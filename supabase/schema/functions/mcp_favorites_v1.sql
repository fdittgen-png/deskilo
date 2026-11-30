CREATE OR REPLACE FUNCTION public.mcp_favorites_v1(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('items', public.my_favorites(p_workspace));
$function$
