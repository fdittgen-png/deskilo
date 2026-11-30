-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_invalidate_consent(p_user uuid, p_client text, p_workspace uuid, p_reason text, p_actor text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_workspaces uuid[];
  v_connections int := 0;
  v_confirmations int := 0;
  v_preparations int := 0;
begin
  if p_reason is null or p_reason !~ '^[a-z_]{3,40}$' then
    raise exception 'an invalidation needs its reason';
  end if;
  with revoked as (
    update public.mcp_connection_scopes s set revoked_at = now()
      from public.mcp_connections c
     where s.connection_id = c.id and c.installation_id = public.installation_id()
       and (p_user is null or c.local_user_id = p_user)
       and (p_client is null or c.client_id = p_client)
       and (p_workspace is null or s.workspace_id = p_workspace)
       and s.revoked_at is null
    returning s.workspace_id)
  select coalesce(array_agg(distinct workspace_id order by workspace_id), '{}') into v_workspaces from revoked;

  if p_workspace is null then
    update public.mcp_connections set status = 'revoked', revoked_at = now()
     where installation_id = public.installation_id() and status = 'active'
       and (p_user is null or local_user_id = p_user)
       and (p_client is null or client_id = p_client);
    get diagnostics v_connections = row_count;
    update public.mcp_connection_preparations set status = 'abandoned'
     where installation_id = public.installation_id() and status = 'prepared'
       and (p_user is null or local_user_id = p_user)
       and (p_client is null or client_id = p_client);
    get diagnostics v_preparations = row_count;
  end if;

  -- A native confirmation waiting on a consent that just ended authorises
  -- nothing; the dispatcher would refuse it anyway, this keeps its status
  -- truthful.
  update public.mcp_action_confirmations set status = 'revoked'
   where installation_id = public.installation_id() and status in ('pending', 'acknowledged')
     and (p_user is null or local_user_id = p_user)
     and (p_client is null or client_id = p_client)
     and (p_workspace is null or workspace_id = p_workspace);
  get diagnostics v_confirmations = row_count;

  if cardinality(v_workspaces) > 0 or v_connections > 0 or v_confirmations > 0 or v_preparations > 0 then
    insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
    values (public.installation_id(), 'mcp_consent_invalidated', coalesce(p_actor, 'system'), p_user,
            jsonb_strip_nulls(jsonb_build_object(
              'reason', p_reason, 'client_id', p_client, 'workspace_id', p_workspace,
              'workspaces', to_jsonb(v_workspaces), 'connections', v_connections,
              'confirmations', v_confirmations, 'preparations', v_preparations)));
  end if;
  return jsonb_build_object(
    'installation_id', public.installation_id(),
    'scope', case when p_workspace is null then 'connection' else 'workspace' end,
    'client_id', p_client,
    'workspaces', to_jsonb(v_workspaces),
    'connections', v_connections);
end;
$function$
