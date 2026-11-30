CREATE OR REPLACE FUNCTION public.operator_set_identity_federation_client(p_client_id uuid, p_enabled boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  update public.identity_federation_clients set enabled = p_enabled
    where client_id = p_client_id;
  if not found then raise exception 'identity client not registered'; end if;
end;
$function$
