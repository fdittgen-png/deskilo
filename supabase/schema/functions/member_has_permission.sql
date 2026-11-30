CREATE OR REPLACE FUNCTION public.member_has_permission(p_member_id uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.member_permission_raw(p_member_id, perm)
      or (perm = 'deployToDev' and public.member_permission_raw(p_member_id, 'deployToProd'));
$function$
