-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.operator_disable_mcp_runtime(p_installation_id uuid, p_reason text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_result jsonb;
begin
  if p_installation_id is distinct from public.installation_id() then
    raise exception 'this database is installation %, not %', public.installation_id(), p_installation_id;
  end if;
  if p_reason is null or p_reason not in ('pilot_failed', 'rollback', 'incident', 'operator_request') then
    raise exception 'a disable names its reason: pilot_failed, rollback, incident or operator_request';
  end if;
  v_result := public.operator_set_mcp_runtime(false);
  insert into public.database_authority_audit (installation_id, action, actor, detail)
  values (public.installation_id(), 'runtime_disable_reason', 'operator',
          jsonb_build_object('reason', p_reason));
  return v_result || jsonb_build_object('reason', p_reason);
end;
$function$
