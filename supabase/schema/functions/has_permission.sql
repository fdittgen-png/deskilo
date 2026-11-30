CREATE OR REPLACE FUNCTION public.has_permission(ws uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.has_permission_raw(ws, perm)
      or (perm = 'deployToDev' and public.has_permission_raw(ws, 'deployToProd'));
$function$
