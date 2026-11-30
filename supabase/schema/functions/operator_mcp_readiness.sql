-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_mcp_readiness()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_runtime public.mcp_runtime;
  v_guard jsonb := public.mcp_facade_guard_status();
  v_authority public.identity_authority;
  v_catalogue jsonb := public.mcp_operation_catalogue();
  v_limits public.mcp_limits;
  v_admins int;
  v_admins_unbound int;
  v_admin_digest text;
  v_clients jsonb;
  v_unclassified jsonb;
  v_ceiling text[] := public.mcp_disclosure_ceiling();
  v_ceiling_unknown jsonb;
  v_basis jsonb;
  v_blockers text[] := '{}';
begin
  select * into v_runtime from public.mcp_runtime;
  select * into v_authority from public.identity_authority;
  select * into v_limits from public.mcp_limits;
  select count(*)::int,
         (count(*) filter (where not exists (
            select 1 from public.identity_bindings b
             where b.id = a.binding_id and b.status = 'active')))::int,
         md5(coalesce(string_agg(a.id::text || ':' || a.can_provision::text, ',' order by a.id), ''))
    into v_admins, v_admins_unbound, v_admin_digest
    from public.database_administrators a
   where a.installation_id = public.installation_id() and a.status = 'active';
  select coalesce(jsonb_agg(client_id order by client_id), '[]'::jsonb) into v_clients
    from public.mcp_clients where status = 'active';
  -- An implemented operation whose answer is not classified would be
  -- projected to nothing today and to whatever a later patch adds.
  select coalesce(jsonb_agg(k order by k), '[]'::jsonb) into v_unclassified
    from jsonb_each(v_catalogue->'operations') e(k, v)
   where coalesce((v->>'dispatch')::boolean, false)
     and (jsonb_typeof(v->'output') is distinct from 'array'
          or jsonb_array_length(v->'output') = 0);
  select coalesce(jsonb_agg(f order by f), '[]'::jsonb) into v_ceiling_unknown
    from unnest(v_ceiling) f
   where not f = any (public.mcp_optional_field_names());

  if not coalesce((v_guard->>'pre_request_installed')::boolean, false)
     or jsonb_array_length(v_guard->'tables_without_denial') > 0 then
    v_blockers := array_append(v_blockers, 'facade_guard_incomplete');
  end if;
  if v_authority is null then
    v_blockers := array_append(v_blockers, 'no_identity_authority');
  end if;
  if v_admins = 0 then
    v_blockers := array_append(v_blockers, 'no_database_administrator');
  end if;
  if v_admins_unbound > 0 then
    v_blockers := array_append(v_blockers, 'administrator_without_identity');
  end if;
  if jsonb_array_length(v_clients) = 0 then
    v_blockers := array_append(v_blockers, 'no_active_mcp_client');
  end if;
  if jsonb_array_length(v_unclassified) > 0 then
    v_blockers := array_append(v_blockers, 'unclassified_operation_output');
  end if;
  if jsonb_array_length(v_ceiling_unknown) > 0 then
    v_blockers := array_append(v_blockers, 'disclosure_ceiling_unknown_field');
  end if;
  if v_limits is null then
    v_blockers := array_append(v_blockers, 'limits_missing');
  end if;

  -- What activation depends on. Anything that changes one of these after
  -- the operator inspected makes the evidence stale.
  v_basis := jsonb_build_object(
    'installation_id', public.installation_id(),
    'epoch', v_runtime.epoch,
    'schema_version', public.deskilo_schema_version(),
    'catalogue', md5(v_catalogue::text),
    'guard', v_guard,
    'authority', case when v_authority is null then null else jsonb_build_object(
      'kind', v_authority.kind, 'issuer', v_authority.issuer,
      'oidc_provider', v_authority.oidc_provider) end,
    'administrators', v_admin_digest,
    'clients', v_clients,
    'limits', case when v_limits is null then null else jsonb_build_object(
      'calls_per_minute', v_limits.calls_per_minute,
      'mutations_per_minute', v_limits.mutations_per_minute,
      'workspace_calls_per_day', v_limits.workspace_calls_per_day) end,
    'disclosure_ceiling', to_jsonb(v_ceiling));

  return jsonb_build_object(
    'installation_id', public.installation_id(),
    'epoch', v_runtime.epoch,
    'enabled', v_runtime.enabled,
    'schema_version', public.deskilo_schema_version(),
    'catalogue_version', v_catalogue->>'version',
    'catalogue_digest', md5(v_catalogue::text),
    'guard', v_guard,
    'areas', jsonb_build_object(
      'canonical_federation', jsonb_build_object(
        'authority_kind', v_authority.kind,
        'issuer', v_authority.issuer,
        'oidc_provider', v_authority.oidc_provider,
        'active_bindings', (select count(*) from public.identity_bindings
                             where installation_id = public.installation_id() and status = 'active'),
        'federation_clients', (select count(*) from public.identity_federation_clients),
        'federation_clients_enabled', (select count(*) from public.identity_federation_clients
                                        where enabled)),
      'database_eligibility', jsonb_build_object(
        'administrators', v_admins,
        'administrators_without_identity', v_admins_unbound,
        'eligible_users', (select count(*) from public.mcp_eligibility_grants
                            where installation_id = public.installation_id()
                              and status = 'active' and expires_at > now()),
        'pending_requests', (select count(*) from public.mcp_eligibility_requests
                              where installation_id = public.installation_id()
                                and status = 'pending')),
      'workspace_exposure', jsonb_build_object(
        'workspaces_with_policy', (select count(*) from public.workspace_mcp_policies
                                    where installation_id = public.installation_id()),
        'workspaces_exposed', (select count(*) from public.workspace_mcp_policies p
                                where p.installation_id = public.installation_id() and p.enabled
                                  and cardinality(p.operations) > 0
                                  and public.feature_effective(p.workspace_id, 'mcpAccess'))),
      'user_consent', jsonb_build_object(
        'active_connections', (select count(*) from public.mcp_connections
                                where installation_id = public.installation_id()
                                  and status = 'active')),
      'mcp_runtime', jsonb_build_object(
        'enabled', v_runtime.enabled,
        'epoch', v_runtime.epoch,
        'active_clients', v_clients,
        'limits', v_basis->'limits',
        'disclosure_ceiling_fields', cardinality(v_ceiling),
        'unclassified_operations', v_unclassified,
        'unknown_ceiling_fields', v_ceiling_unknown)),
    'blockers', to_jsonb(v_blockers),
    'fingerprint', md5(v_basis::text));
end;
$function$
