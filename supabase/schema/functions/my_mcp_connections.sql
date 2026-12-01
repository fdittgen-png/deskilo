-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_mcp_connections()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.mcp_require_native();
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'client_id', c.client_id,
             'client_name', (select name from public.mcp_clients k where k.client_id = c.client_id),
             'connected_at', c.created_at,
             'workspaces', (select coalesce(jsonb_agg(jsonb_build_object('workspace_id', s.workspace_id,
                              'name', (select name from public.workspaces w where w.id = s.workspace_id),
                              'operations', to_jsonb(s.operations),
                              'optional_fields', to_jsonb(s.optional_fields)) order by s.workspace_id), '[]'::jsonb)
                              from public.mcp_connection_scopes s
                             where s.connection_id = c.id and s.revoked_at is null))
           order by c.created_at)
      from public.mcp_connections c
     where c.installation_id = public.installation_id() and c.local_user_id = auth.uid()
       and c.status = 'active'), '[]'::jsonb);
end;
$function$
