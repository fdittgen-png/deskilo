-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.request_stored(p_workspace_id uuid, p_request_id uuid)
 RETURNS purchase_requests
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v public.purchase_requests;
begin
  select * into v from public.purchase_requests
   where workspace_id = p_workspace_id and request_id = p_request_id;
  if v.id is not null and auth.uid() is not null and v.created_by_user is distinct from auth.uid() then
    perform public.refuse('DKG31', '{"reason": "request_owner"}'::jsonb, 'this request id was sent by someone else');
  end if;
  return v;
end;
$function$
