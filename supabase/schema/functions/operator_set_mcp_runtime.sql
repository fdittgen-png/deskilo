-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_set_mcp_runtime(p_enabled boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_status jsonb := public.mcp_facade_guard_status();
begin
  if p_enabled and (not (v_status->>'pre_request_installed')::boolean
                    or jsonb_array_length(v_status->'tables_without_denial') > 0) then
    raise exception 'MCP stays off: the delegated-token guard is not complete (%)', v_status;
  end if;
  if p_enabled and not exists (select 1 from public.database_administrators
                                where installation_id = public.installation_id() and status = 'active') then
    raise exception 'MCP stays off: no database administrator governs it; provision one first';
  end if;
  update public.mcp_runtime set enabled = p_enabled;
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), case when p_enabled then 'runtime_enabled' else 'runtime_disabled' end,
          'operator', v_status);
  return jsonb_build_object('enabled', p_enabled, 'guard', v_status,
                            'epoch', (select epoch from public.mcp_runtime));
end;
$function$
