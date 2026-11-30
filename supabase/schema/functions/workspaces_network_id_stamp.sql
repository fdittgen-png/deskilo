CREATE OR REPLACE FUNCTION public.workspaces_network_id_stamp()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  new.network_id := public.installation_id()::text || ':' || new.id::text;
  return new;
end;
$function$
