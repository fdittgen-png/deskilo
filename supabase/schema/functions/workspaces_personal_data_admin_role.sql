CREATE OR REPLACE FUNCTION public.workspaces_personal_data_admin_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.ensure_personal_data_admin_role(new.id);
  return null;
end $function$
