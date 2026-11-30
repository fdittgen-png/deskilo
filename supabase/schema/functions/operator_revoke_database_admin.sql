CREATE OR REPLACE FUNCTION public.operator_revoke_database_admin(p_target uuid)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.revoke_database_admin_internal(p_target, 'operator');
$function$
