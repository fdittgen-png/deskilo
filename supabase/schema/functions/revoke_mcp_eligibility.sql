-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_mcp_eligibility(p_subject uuid, p_reason text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_count int;
begin
  perform public.require_database_reviewer();
  perform pg_advisory_xact_lock(hashtextextended('mcp_eligibility|' || p_subject, 1611));
  update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and local_user_id = p_subject and status = 'active';
  get diagnostics v_count = row_count;
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id, detail)
  values (public.installation_id(), 'eligibility_revoked', 'admin:' || auth.uid(), p_subject,
          jsonb_build_object('reason', left(coalesce(p_reason, ''), 500)));
  return jsonb_build_object('status', case when v_count > 0 then 'revoked' else 'unchanged' end);
end;
$function$
