CREATE OR REPLACE FUNCTION public.setting_origin(p_workspace uuid, p_key text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case
    when p_workspace is not null and exists (select 1 from public.setting_values s
           where s.scope = 'workspace' and s.workspace_id = p_workspace and s.key = p_key and s.valid_to is null)
      then 'workspace'
    when exists (select 1 from public.setting_values s
           where s.scope = 'platform' and s.key = p_key and s.valid_to is null)
      then 'platform'
    else 'default'
  end;
$function$
