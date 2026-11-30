CREATE OR REPLACE FUNCTION public.operator_grant_database_admin(p_target uuid, p_can_provision boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE sql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select public.grant_database_admin_internal(p_target, p_can_provision, 'operator');
$function$
