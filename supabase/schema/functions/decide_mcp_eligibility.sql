-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.decide_mcp_eligibility(p_subject uuid, p_decision_id uuid, p_approve boolean, p_expected_revision integer DEFAULT NULL::integer, p_valid_days integer DEFAULT 90, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_reviewer uuid := public.require_database_reviewer();
  v_prior public.mcp_eligibility_grants;
  v_request public.mcp_eligibility_requests;
  v_binding uuid;
  v_days integer := coalesce(p_valid_days, 90);
begin
  if p_decision_id is null then raise exception 'a decision needs its id'; end if;
  if v_days < 1 or v_days > 365 then raise exception 'eligibility lasts 1 to 365 days'; end if;
  if p_subject = auth.uid() then raise exception 'nobody decides their own eligibility'; end if;
  perform pg_advisory_xact_lock(hashtextextended('mcp_eligibility|' || p_subject, 1611));

  select * into v_prior from public.mcp_eligibility_grants where decision_id = p_decision_id;
  if v_prior.id is not null then
    if v_prior.local_user_id <> p_subject or (v_prior.decision = 'approved') <> p_approve then
      return jsonb_build_object('status', 'conflict', 'reason', 'decision_id_reused');
    end if;
    return jsonb_build_object('status', 'replayed', 'decision', v_prior.decision,
                              'current', v_prior.status);
  end if;

  select id into v_binding from public.identity_bindings
   where local_user_id = p_subject and status = 'active' and installation_id = public.installation_id();
  if v_binding is null then
    return jsonb_build_object('status', 'refused', 'reason', 'no_identity_binding');
  end if;
  select * into v_request from public.mcp_eligibility_requests
   where installation_id = public.installation_id() and local_user_id = p_subject and status = 'pending';
  if p_expected_revision is not null and coalesce(v_request.revision, 0) <> p_expected_revision then
    return jsonb_build_object('status', 'conflict', 'reason', 'request_changed');
  end if;

  if p_approve then
    -- #1631 — replacing a CURRENT approval is a renewal: consent survives.
    -- Replacing a lapsed one is not, and its connections end.
    perform set_config('deskilo.mcp_eligibility_renewal',
      case when exists (select 1 from public.mcp_eligibility_grants
                         where installation_id = public.installation_id() and local_user_id = p_subject
                           and status = 'active' and expires_at > now())
           then p_subject::text else '' end, true);
    update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
     where installation_id = public.installation_id() and local_user_id = p_subject and status = 'active';
    perform set_config('deskilo.mcp_eligibility_renewal', '', true);
  end if;
  insert into public.mcp_eligibility_grants
    (installation_id, binding_id, local_user_id, decision_id, request_id, decision, status,
     decided_by, expires_at, reason)
  values (public.installation_id(), v_binding, p_subject, p_decision_id, v_request.id,
          case when p_approve then 'approved' else 'rejected' end,
          case when p_approve then 'active' else 'rejected' end,
          auth.uid(), case when p_approve then now() + make_interval(days => v_days) end,
          coalesce(p_reason, ''));
  if v_request.id is not null then
    update public.mcp_eligibility_requests
       set status = case when p_approve then 'approved' else 'rejected' end
     where id = v_request.id;
  end if;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
  values (public.installation_id(), case when p_approve then 'eligibility_approved' else 'eligibility_rejected' end,
          'admin:' || auth.uid(), p_subject,
          jsonb_build_object('decision_id', p_decision_id, 'valid_days', v_days, 'reviewer', v_reviewer));
  return jsonb_build_object('status', 'decided', 'decision', case when p_approve then 'approved' else 'rejected' end);
end;
$function$
