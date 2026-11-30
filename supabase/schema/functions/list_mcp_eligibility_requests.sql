-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.list_mcp_eligibility_requests()
 RETURNS TABLE(request_id uuid, local_user_id uuid, email text, revision integer, requested_at timestamp with time zone)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public', 'auth'
AS $function$
begin
  perform public.require_database_reviewer();
  return query
    select r.id, r.local_user_id, u.email::text, r.revision, r.requested_at
      from public.mcp_eligibility_requests r join auth.users u on u.id = r.local_user_id
     where r.installation_id = public.installation_id() and r.status = 'pending'
     order by r.requested_at, r.id;
end;
$function$
