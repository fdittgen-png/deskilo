-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.instance_grant_mcp_eligibility(p_subject uuid, p_reason text, p_days integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reason text := btrim(coalesce(p_reason, ''));
  v_binding uuid;
  v_request public.mcp_eligibility_requests;
  v_grant public.mcp_eligibility_grants;
  v_self boolean := p_subject = auth.uid();
begin
  perform public.instance_operator_require(true);
  if not public.mcp_google_session() then
    raise exception 'sign in with Google to grant assistant access';
  end if;
  if p_days is null or p_days < 1 or p_days > 30 then
    raise exception 'an operator grant lasts 1 to 30 days';
  end if;
  if v_reason = '' or length(v_reason) > 500 then
    raise exception 'name the reason for this grant (up to 500 characters)';
  end if;
  -- The same lock as provisioning an administrator: nobody becomes one
  -- between this check and the grant.
  perform pg_advisory_xact_lock(hashtextextended('database_administrators', 1608));
  if exists (select 1 from public.database_administrators
              where installation_id = public.installation_id() and status = 'active'
                and local_user_id is distinct from auth.uid()) then
    raise exception 'another database administrator decides assistant access here';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('mcp_eligibility|' || p_subject, 1611));
  select id into v_binding from public.identity_bindings
   where local_user_id = p_subject and status = 'active' and installation_id = public.installation_id();
  if v_binding is null then
    raise exception 'that person has no verified identity binding here';
  end if;
  select * into v_request from public.mcp_eligibility_requests
   where installation_id = public.installation_id() and local_user_id = p_subject and status = 'pending';
  update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and local_user_id = p_subject and status = 'active';
  insert into public.mcp_eligibility_grants
    (installation_id, binding_id, local_user_id, decision_id, request_id, decision, status,
     decided_by, expires_at, reason)
  values (public.installation_id(), v_binding, p_subject, gen_random_uuid(), v_request.id,
          'approved', 'active', auth.uid(), now() + make_interval(days => p_days), v_reason)
  returning * into v_grant;
  if v_request.id is not null then
    update public.mcp_eligibility_requests set status = 'approved' where id = v_request.id;
  end if;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
  values (public.installation_id(), 'eligibility_granted_by_operator', 'instance:' || auth.uid(), p_subject,
          jsonb_build_object('decision_id', v_grant.decision_id, 'grant_id', v_grant.id,
                             'valid_days', p_days, 'reason', v_reason, 'self_grant', v_self));
  perform public.instance_notify_operators(
    case when v_self then 'mcp_self_grant' else 'mcp_operator_grant' end, v_grant.id::text,
    jsonb_build_object('subject', public.mcp_person_name(p_subject),
                       'granted_by', public.mcp_person_name(auth.uid()),
                       'self_grant', v_self, 'valid_days', p_days,
                       'expires_at', v_grant.expires_at, 'reason', v_reason),
    auth.uid());
  return jsonb_build_object('status', 'granted', 'self_grant', v_self,
                            'expires_at', v_grant.expires_at);
end;
$function$
