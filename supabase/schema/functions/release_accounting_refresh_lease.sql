CREATE OR REPLACE FUNCTION public.release_accounting_refresh_lease(p_connection_id uuid, p_holder text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  update public.accounting_connections c
     set refresh_lease_holder = null, refresh_lease_until = null
   where c.id = p_connection_id and c.refresh_lease_holder = p_holder;
end;
$function$
