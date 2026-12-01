-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_policy_status(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_policy public.workspace_mcp_policies;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'only those who manage integrations configure MCP exposure';
  end if;
  select * into v_policy from public.workspace_mcp_policies where workspace_id = p_workspace_id;
  return jsonb_build_object(
    'workspace_id', p_workspace_id,
    'revision', coalesce(v_policy.revision, 0),
    'enabled', coalesce(v_policy.enabled, false),
    'operations', to_jsonb(coalesce(v_policy.operations, '{}'::text[])),
    'target_ceiling', coalesce(v_policy.target_ceiling, 'own'),
    'allowed_clients', to_jsonb(v_policy.allowed_clients),
    'optional_fields', to_jsonb(coalesce(v_policy.optional_fields, '{}'::text[])),
    'available_optional_fields', to_jsonb(public.mcp_disclosure_ceiling()),
    'feature_enabled', public.feature_effective(p_workspace_id, 'mcpAccess'),
    'available_operations', (
      select coalesce(jsonb_agg(k order by k), '[]'::jsonb)
        from jsonb_each(public.mcp_operation_catalogue()->'operations') e(k, v)
       where (v->>'dispatch')::boolean));
end;
$function$
