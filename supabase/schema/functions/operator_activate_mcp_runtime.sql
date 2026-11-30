-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_activate_mcp_runtime(p_installation_id uuid, p_epoch integer, p_fingerprint text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ready jsonb;
  v_result jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('mcp_runtime_activation', 1633));
  v_ready := public.operator_mcp_readiness();
  if p_installation_id is distinct from (v_ready->>'installation_id')::uuid then
    raise exception 'MCP stays off: this database is installation %, not %',
      v_ready->>'installation_id', p_installation_id;
  end if;
  if p_epoch is distinct from (v_ready->>'epoch')::integer then
    raise exception 'MCP stays off: the inspected epoch % is not this database''s epoch %',
      p_epoch, v_ready->>'epoch';
  end if;
  if p_fingerprint is distinct from v_ready->>'fingerprint' then
    raise exception 'MCP stays off: the readiness evidence is stale; inspect again';
  end if;
  if jsonb_array_length(v_ready->'blockers') > 0 then
    raise exception 'MCP stays off: not ready (%)', v_ready->'blockers';
  end if;
  if (v_ready->>'enabled')::boolean then
    return jsonb_build_object('enabled', true, 'unchanged', true,
                              'epoch', (v_ready->>'epoch')::integer,
                              'fingerprint', p_fingerprint);
  end if;
  v_result := public.operator_set_mcp_runtime(true);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'runtime_activation_checked', 'operator',
          jsonb_build_object('fingerprint', p_fingerprint, 'epoch', p_epoch,
                             'schema_version', v_ready->'schema_version'));
  return v_result || jsonb_build_object('unchanged', false, 'fingerprint', p_fingerprint);
end;
$function$
