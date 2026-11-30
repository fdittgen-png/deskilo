CREATE OR REPLACE FUNCTION public.accounting_connections_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.accounting_connector_member(p_workspace_id, 'read');
  return coalesce((select jsonb_agg(public.accounting_connection_json(c)
                                    order by c.revoked_at nulls first, c.created_datetime desc)
                     from public.accounting_connections c
                     where c.workspace_id = p_workspace_id and c.target_id <> 'hmrc_mtd'), '[]'::jsonb);
end;
$function$
