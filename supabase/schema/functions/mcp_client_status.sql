CREATE OR REPLACE FUNCTION public.mcp_client_status(p_client_id text)
 RETURNS text
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce((select case status when 'active' then 'approved' else 'blocked' end
                     from public.mcp_clients where client_id = p_client_id), 'waiting');
$function$
