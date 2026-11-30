-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_my_operations(p_installation_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_client text := auth.jwt()->>'client_id';
  v_binding uuid := public.my_active_binding();
  v_connection public.mcp_connections;
  v_workspaces jsonb := '[]'::jsonb;
  v_operations text[] := '{}';
  v_row record;
  v_ops text[];
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_installation_id is distinct from public.installation_id()
     or not (select enabled from public.mcp_runtime)
     or v_client is null or v_binding is null
     or not exists (select 1 from public.mcp_eligibility_grants
                     where installation_id = public.installation_id() and local_user_id = auth.uid()
                       and binding_id = v_binding and status = 'active' and expires_at > now()) then
    return jsonb_build_object('workspaces', '[]'::jsonb, 'operations', '[]'::jsonb);
  end if;
  select * into v_connection from public.mcp_connections
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and binding_id = v_binding and client_id = v_client and status = 'active';
  if v_connection.id is null then
    return jsonb_build_object('workspaces', '[]'::jsonb, 'operations', '[]'::jsonb);
  end if;
  for v_row in
    select w.id, w.name, p.operations as policy_ops, s.operations as scope_ops,
           p.target_ceiling as policy_ceiling, s.target_ceiling as scope_ceiling
      from public.members m
      join public.workspaces w on w.id = m.workspace_id
      join public.workspace_mcp_policies p on p.workspace_id = w.id and p.enabled
      join public.mcp_connection_scopes s on s.workspace_id = w.id
                                          and s.connection_id = v_connection.id and s.revoked_at is null
     where m.user_id = auth.uid() and m.status = 'active'
       and public.feature_effective(w.id, 'mcpAccess')
       and (p.allowed_clients is null or v_client = any (p.allowed_clients))
     order by w.name, w.id
  loop
    select coalesce(array_agg(o order by o), '{}') into v_ops
      from unnest(v_row.policy_ops) o
     where o = any (v_row.scope_ops)
       and (public.mcp_operation_catalogue()->'operations'->o->>'authority' <> 'permission'
            or public.has_permission(v_row.id,
                 public.mcp_operation_catalogue()->'operations'->o->>'permission'))
       and (public.mcp_operation_catalogue()->'operations'->o->>'scope' <> 'workspace'
            or o = 'get_capabilities'
            or (v_row.policy_ceiling = 'workspace' and v_row.scope_ceiling = 'workspace'));
    if cardinality(v_ops) > 0 then
      v_workspaces := v_workspaces || jsonb_build_object('workspace_id', v_row.id, 'name', v_row.name,
                                                         'operations', to_jsonb(v_ops));
      v_operations := array(select distinct x from unnest(v_operations || v_ops) x order by 1);
    end if;
  end loop;
  return jsonb_build_object('workspaces', v_workspaces, 'operations', to_jsonb(v_operations));
end;
$function$
