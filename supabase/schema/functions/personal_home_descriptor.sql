CREATE OR REPLACE FUNCTION public.personal_home_descriptor()
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('installation_id', i.installation_id, 'roles', to_jsonb(i.roles))
    from public.installation_identity i;
$function$
