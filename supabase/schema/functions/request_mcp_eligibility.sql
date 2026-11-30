-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_mcp_eligibility()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_binding uuid := public.my_active_binding();
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if v_binding is null then raise exception 'no verified identity binding'; end if;
  if not public.mcp_has_google_identity() then
    raise exception 'link your Google account first: assistants use your Google sign-in';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('mcp_eligibility|' || auth.uid(), 1611));
  if not exists (select 1 from public.mcp_eligibility_requests
                  where installation_id = public.installation_id() and local_user_id = auth.uid()
                    and status = 'pending') then
    insert into public.mcp_eligibility_requests (installation_id, binding_id, local_user_id)
    values (public.installation_id(), v_binding, auth.uid());
  end if;
  return public.my_database_capabilities();
end;
$function$
