CREATE OR REPLACE FUNCTION public.instance_revoke_database_admin(p_target uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.instance_operator_require(true);
  return public.revoke_database_admin_internal(p_target, 'instance:' || auth.uid());
end;
$function$
