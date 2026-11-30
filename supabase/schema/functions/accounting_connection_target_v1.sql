CREATE OR REPLACE FUNCTION public.accounting_connection_target_v1(p_connection_id uuid)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select c.target_id from public.accounting_connections c where c.id = p_connection_id;
$function$
