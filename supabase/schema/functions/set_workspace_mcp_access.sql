-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_mcp_access(p_workspace_id uuid, p_enabled boolean, p_expected boolean DEFAULT NULL::boolean)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_current jsonb;
  v_before boolean;
begin
  perform public.mcp_require_native();
  if p_enabled is null then raise exception 'say on or off'; end if;
  if not public.has_permission(p_workspace_id, 'manageIntegrations') then
    raise exception 'only those who manage integrations switch assistants on or off here';
  end if;
  select coalesce(feature_flags, '{}'::jsonb) into v_current
    from public.workspaces where id = p_workspace_id for update;
  if not found then raise exception 'unknown workspace'; end if;
  v_before := public.feature_raw(v_current, 'mcpAccess');
  if p_expected is not null and v_before is distinct from p_expected then
    raise exception using errcode = 'DK409',
      message = 'the features changed since they were read: mcpAccess';
  end if;
  if v_before is distinct from p_enabled then
    perform public.feature_flags_write(p_workspace_id, jsonb_build_object('mcpAccess', p_enabled), null,
      '{"source": "by_hand", "place": "assistant_access"}'::jsonb);
    insert into public.database_authority_audit (installation_id, action, actor, detail)
    values (public.installation_id(),
            case when p_enabled then 'workspace_mcp_access_on' else 'workspace_mcp_access_off' end,
            'member:' || auth.uid(), jsonb_build_object('workspace_id', p_workspace_id));
  end if;
  return jsonb_build_object('workspace_id', p_workspace_id, 'mcp_access', p_enabled,
                            'unchanged', v_before is not distinct from p_enabled);
end;
$function$
