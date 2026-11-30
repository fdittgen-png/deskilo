-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_database_capabilities()
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_binding uuid := public.my_active_binding();
  v_admin public.database_administrators;
  v_grant public.mcp_eligibility_grants;
  v_request public.mcp_eligibility_requests;
  v_eligibility text;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  select * into v_admin from public.database_administrators
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and status = 'active' and binding_id = v_binding;
  select * into v_grant from public.mcp_eligibility_grants
   where installation_id = public.installation_id() and local_user_id = auth.uid()
     and status = 'active' and binding_id = v_binding;
  select * into v_request from public.mcp_eligibility_requests
   where installation_id = public.installation_id() and local_user_id = auth.uid() and status = 'pending';
  v_eligibility := case
    when v_binding is null then 'no_identity'
    when v_grant.id is not null and v_grant.expires_at > now() then 'eligible'
    when v_grant.id is not null then 'expired'
    when v_request.id is not null then 'requested'
    else 'not_requested' end;
  return jsonb_build_object(
    'installation_id', public.installation_id(),
    'runtime_enabled', (select enabled from public.mcp_runtime),
    'database_administrator', v_admin.id is not null,
    'can_provision', coalesce(v_admin.can_provision, false),
    'mcp_eligibility', v_eligibility,
    'eligible_until', case when v_eligibility = 'eligible' then v_grant.expires_at end,
    'request_revision', v_request.revision);
end;
$function$
