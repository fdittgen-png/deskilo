-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_reset_mcp_authority(p_installation_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_runtime public.mcp_runtime;
  v_grants int;
  v_admins int;
  v_requests int;
  v_consent jsonb;
begin
  if p_installation_id is distinct from public.installation_id() then
    raise exception 'this database is installation %, not %', public.installation_id(), p_installation_id;
  end if;
  if coalesce(length(btrim(p_reason)), 0) = 0 or length(p_reason) > 500 then
    raise exception 'a reset needs its reason (1 to 500 characters)';
  end if;
  select * into v_runtime from public.mcp_runtime for update;
  if v_runtime.enabled then
    raise exception 'switch the MCP runtime off before resetting its authority';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('database_administrators', 1608));

  v_consent := public.mcp_invalidate_consent(null, null, null, 'authority_reset', 'operator');
  update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and status = 'active';
  get diagnostics v_grants = row_count;
  update public.mcp_eligibility_requests set status = 'withdrawn'
   where installation_id = public.installation_id() and status = 'pending';
  get diagnostics v_requests = row_count;
  update public.database_administrators set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and status = 'active';
  get diagnostics v_admins = row_count;
  update public.mcp_action_confirmations set status = 'revoked'
   where installation_id = public.installation_id() and status in ('pending', 'acknowledged');
  update public.mcp_runtime set epoch = v_runtime.epoch + 1;

  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'authority_reset', 'operator',
          jsonb_build_object('reason', p_reason, 'epoch', v_runtime.epoch + 1,
                             'eligibility_revoked', v_grants, 'requests_withdrawn', v_requests,
                             'administrators_revoked', v_admins,
                             'connections_revoked', (v_consent->>'connections')::int));
  return jsonb_build_object(
    'installation_id', public.installation_id(), 'epoch', v_runtime.epoch + 1,
    'eligibility_revoked', v_grants, 'requests_withdrawn', v_requests,
    'administrators_revoked', v_admins, 'connections_revoked', (v_consent->>'connections')::int);
end;
$function$
