-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.save_mcp_policy(p_workspace_id uuid, p_expected_revision integer, p_mutation_id uuid, p_enabled boolean, p_operations text[], p_target_ceiling text, p_allowed_clients text[] DEFAULT NULL::text[], p_optional_fields text[] DEFAULT NULL::text[])
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_policy public.workspace_mcp_policies;
  v_prior public.workspace_mcp_policy_revisions;
  v_ops text[];
  v_fields text[];
  v_payload jsonb;
  v_op text;
  v_client text;
  v_field text;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if p_mutation_id is null then raise exception 'a policy save needs its mutation id'; end if;
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'only those who manage integrations configure MCP exposure';
  end if;
  if p_target_ceiling not in ('own', 'workspace') then
    raise exception 'unknown target ceiling %', p_target_ceiling;
  end if;
  select coalesce(array_agg(distinct o order by o), '{}') into v_ops from unnest(coalesce(p_operations, '{}')) o;
  foreach v_op in array v_ops loop
    if not coalesce((public.mcp_operation_catalogue()->'operations'->v_op->>'dispatch')::boolean, false) then
      raise exception 'unknown or unimplemented operation %', v_op;
    end if;
  end loop;
  if p_allowed_clients is not null then
    foreach v_client in array p_allowed_clients loop
      if not exists (select 1 from public.mcp_clients where client_id = v_client and status = 'active') then
        raise exception 'client % is not approved on this instance', v_client;
      end if;
    end loop;
  end if;
  if p_enabled and not public.feature_effective(p_workspace_id, 'mcpAccess') then
    raise exception 'the MCP feature is off for this workspace';
  end if;

  insert into public.workspace_mcp_policies (workspace_id, installation_id)
  values (p_workspace_id, public.installation_id()) on conflict (workspace_id) do nothing;
  select * into v_policy from public.workspace_mcp_policies where workspace_id = p_workspace_id for update;

  if p_optional_fields is null then
    select coalesce(array_agg(f order by f), '{}') into v_fields from unnest(v_policy.optional_fields) f
     where f = any (public.mcp_optional_field_names());
  else
    v_fields := public.mcp_clean_optional_fields(p_optional_fields);
    foreach v_field in array v_fields loop
      if not (v_field = any (public.mcp_disclosure_ceiling())) then
        raise exception 'field % is above this database''s disclosure maximum', v_field;
      end if;
    end loop;
  end if;
  v_payload := jsonb_build_object('enabled', p_enabled, 'operations', to_jsonb(v_ops),
    'target_ceiling', p_target_ceiling,
    'allowed_clients', to_jsonb((select array_agg(distinct c order by c) from unnest(p_allowed_clients) c)),
    'optional_fields', to_jsonb(v_fields));

  select * into v_prior from public.workspace_mcp_policy_revisions
   where workspace_id = p_workspace_id and mutation_id = p_mutation_id;
  if v_prior.id is not null then
    if v_prior.payload = v_payload then
      return jsonb_build_object('status', 'replayed', 'revision', v_prior.revision);
    end if;
    return jsonb_build_object('status', 'conflict', 'reason', 'mutation_id_reused');
  end if;
  if v_policy.revision <> coalesce(p_expected_revision, -1) then
    return jsonb_build_object('status', 'conflict', 'reason', 'stale_revision',
                              'revision', v_policy.revision);
  end if;

  insert into public.workspace_mcp_policy_revisions (workspace_id, revision, mutation_id, payload, saved_by)
  values (p_workspace_id, v_policy.revision + 1, p_mutation_id, v_payload, auth.uid());
  update public.workspace_mcp_policies
     set revision = v_policy.revision + 1, enabled = p_enabled, operations = v_ops,
         target_ceiling = p_target_ceiling,
         allowed_clients = (select array_agg(distinct c order by c) from unnest(p_allowed_clients) c),
         optional_fields = v_fields
   where workspace_id = p_workspace_id;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'workspace_policy_saved', 'owner:' || auth.uid(),
          jsonb_build_object('workspace_id', p_workspace_id, 'revision', v_policy.revision + 1));
  return jsonb_build_object('status', 'saved', 'revision', v_policy.revision + 1);
end;
$function$
