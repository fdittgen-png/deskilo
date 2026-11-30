-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.withdraw_mcp_eligibility()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  update public.mcp_eligibility_requests set status = 'withdrawn'
   where installation_id = public.installation_id() and local_user_id = auth.uid() and status = 'pending';
  update public.mcp_eligibility_grants set status = 'revoked', revoked_at = now()
   where installation_id = public.installation_id() and local_user_id = auth.uid() and status = 'active';
  insert into public.database_authority_audit (installation_id, action, actor, target_user_id)
  values (public.installation_id(), 'eligibility_withdrawn', 'self', auth.uid());
  return public.my_database_capabilities();
end;
$function$
