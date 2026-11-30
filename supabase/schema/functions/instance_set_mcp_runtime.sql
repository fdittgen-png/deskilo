-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_set_mcp_runtime(p_enabled boolean, p_reason text DEFAULT 'operator_request'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ready jsonb;
  v_probe jsonb;
  v_result jsonb;
begin
  perform public.instance_operator_require(true);
  if p_enabled then
    v_probe := public.mcp_endpoint_probe_settle();
    if v_probe->>'state' is distinct from 'deployed'
       or (v_probe->>'requested_at')::timestamptz < now() - make_interval(mins => (public.setting_value(null, 'mcp.probe_freshness_minutes') #>> '{}')::int) then
      raise exception 'MCP stays off: endpoint_not_deployed (%)',
        case when v_probe->>'state' = 'deployed' then 'probe older than ' || (public.setting_value(null, 'mcp.probe_freshness_minutes') #>> '{}') || ' minutes'
             else coalesce(v_probe->>'reason', v_probe->>'state') end
        using hint = 'probe the endpoint again (instance_probe_mcp_endpoint), then turn on';
    end if;
    -- The same evidence the CLI inspects: a fingerprint read now, so the
    -- activation judges the state the operator was shown.
    v_ready := public.operator_mcp_readiness();
    v_result := public.operator_activate_mcp_runtime(public.installation_id(),
      (v_ready->>'epoch')::integer, v_ready->>'fingerprint');
  else
    v_result := public.operator_disable_mcp_runtime(public.installation_id(),
      coalesce(p_reason, 'operator_request'));
  end if;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), case when p_enabled then 'runtime_enabled_in_app' else 'runtime_disabled_in_app' end,
          'instance:' || auth.uid(),
          jsonb_build_object('reason', p_reason, 'endpoint', v_probe->'published_resource'));
  return v_result;
end;
$function$
