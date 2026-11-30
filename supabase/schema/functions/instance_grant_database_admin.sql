CREATE OR REPLACE FUNCTION public.instance_grant_database_admin(p_target uuid, p_can_provision boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  return public.grant_database_admin_internal(p_target, p_can_provision, 'instance:' || auth.uid());
end;
$function$
