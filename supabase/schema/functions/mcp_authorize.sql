-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_authorize(p_installation_id uuid, p_workspace_id uuid, p_operation text)
 RETURNS mcp_call_context
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c public.mcp_call_context;
  v_grant public.mcp_eligibility_grants;
  v_connection public.mcp_connections;
  v_policy public.workspace_mcp_policies;
  v_scope public.mcp_connection_scopes;
  v_member public.members;
begin
  c.installation_id := p_installation_id;
  c.workspace_id := p_workspace_id;
  c.operation := p_operation;
  c.spec := public.mcp_operation_catalogue()->'operations'->p_operation;
  c.client_id := auth.jwt()->>'client_id';
  if c.spec is null or not (c.spec->>'dispatch')::boolean then
    c.refusal := 'unknown_operation'; return c;
  end if;
  if p_installation_id is distinct from public.installation_id() then
    c.refusal := 'wrong_installation'; return c;
  end if;
  if not (select enabled from public.mcp_runtime) then
    c.refusal := 'runtime_disabled'; return c;
  end if;
  if c.client_id is null then
    c.refusal := 'no_client'; return c;
  end if;
  c.binding_id := public.my_active_binding();
  if c.binding_id is null then
    c.refusal := 'no_identity'; return c;
  end if;
  if not public.mcp_has_google_identity() then
    c.refusal := 'no_google_identity'; return c;
  end if;
  select * into v_grant from public.mcp_eligibility_grants
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and binding_id = c.binding_id and status = 'active' and expires_at > now()
   for share;
  if v_grant.id is null then
    c.refusal := 'not_eligible'; return c;
  end if;
  c.grant_id := v_grant.id;
  c.grant_expires_at := v_grant.expires_at;
  select * into v_connection from public.mcp_connections
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and binding_id = c.binding_id and client_id = c.client_id and status = 'active';
  if v_connection.id is null or not exists (select 1 from public.mcp_clients
                                             where client_id = c.client_id and status = 'active') then
    c.refusal := 'no_connection'; return c;
  end if;
  c.connection_id := v_connection.id;
  select * into v_policy from public.workspace_mcp_policies where workspace_id = p_workspace_id for share;
  if v_policy.workspace_id is null or not v_policy.enabled
     or not public.feature_effective(p_workspace_id, 'mcpAccess')
     or not (p_operation = any (v_policy.operations))
     or (v_policy.allowed_clients is not null and not (c.client_id = any (v_policy.allowed_clients))) then
    c.refusal := 'not_exposed'; return c;
  end if;
  c.policy_operations := v_policy.operations;
  select * into v_scope from public.mcp_connection_scopes
   where connection_id = v_connection.id and workspace_id = p_workspace_id and revoked_at is null
   for share;
  if v_scope.connection_id is null or not (p_operation = any (v_scope.operations)) then
    c.refusal := 'no_consent'; return c;
  end if;
  c.scope_operations := v_scope.operations;
  begin
    v_member := public.my_active_member(p_workspace_id);
  exception when others then
    c.refusal := 'not_a_member'; return c;
  end;
  c.member_id := v_member.id;
  if c.spec->>'authority' = 'permission'
     and not public.has_permission(p_workspace_id, c.spec->>'permission') then
    c.refusal := 'forbidden'; return c;
  end if;
  c.ceiling := case when v_policy.target_ceiling = 'workspace' and v_scope.target_ceiling = 'workspace'
                    then 'workspace' else 'own' end;
  if c.spec->>'scope' = 'workspace' and p_operation <> 'get_capabilities' and c.ceiling <> 'workspace' then
    c.refusal := 'target_ceiling'; return c;
  end if;
  return c;
end;
$function$
