-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_disclosed_fields(p_operation text, p_workspace_id uuid)
 RETURNS text[]
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select coalesce(array_agg(f order by f), '{}')
    from jsonb_array_elements_text(coalesce(
           public.mcp_operation_catalogue()->'operations'->p_operation->'optional', '[]'::jsonb)) f
   where auth.uid() is not null and p_workspace_id is not null
     and auth.jwt()->>'client_id' is not null
     and f = any (public.mcp_disclosure_ceiling())
     and exists (select 1 from public.workspace_mcp_policies p
                  where p.workspace_id = p_workspace_id and p.enabled and f = any (p.optional_fields))
     and exists (select 1 from public.mcp_connection_scopes s
                   join public.mcp_connections c on c.id = s.connection_id
                  where s.workspace_id = p_workspace_id and s.revoked_at is null
                    and c.installation_id = public.installation_id() and c.local_user_id = auth.uid()
                    and c.client_id = auth.jwt()->>'client_id' and c.status = 'active'
                    and f = any (s.optional_fields));
$function$
