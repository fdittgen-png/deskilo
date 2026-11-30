CREATE OR REPLACE FUNCTION public.may_deploy(p_from uuid, p_to uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case public.deployment_direction(p_from, p_to)
    when 'dev_to_prod' then public.has_permission(p_to, 'deployToProd')
    else public.has_permission(p_to, 'deployToDev') end;
$function$
