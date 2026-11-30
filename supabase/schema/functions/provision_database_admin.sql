CREATE OR REPLACE FUNCTION public.provision_database_admin(p_target uuid, p_can_provision boolean DEFAULT false)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.require_database_reviewer(true);
  if p_target = auth.uid() then raise exception 'nobody provisions themselves'; end if;
  return public.grant_database_admin_internal(p_target, p_can_provision, 'admin:' || auth.uid());
end;
$function$
