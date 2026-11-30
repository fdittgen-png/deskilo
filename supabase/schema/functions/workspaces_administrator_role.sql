CREATE OR REPLACE FUNCTION public.workspaces_administrator_role()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.ensure_administrator_role(new.id);
  return null;
end $function$
