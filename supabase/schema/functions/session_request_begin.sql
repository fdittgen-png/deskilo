-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_request_begin(p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.session_requests;
begin
  insert into public.session_requests (workspace_id, request_id, operation, digest)
  values (p_workspace_id, p_request_id, p_operation, p_digest)
  on conflict (workspace_id, request_id) do nothing;
  select * into v_r from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id for update;
  if v_r.operation <> p_operation or v_r.digest <> p_digest then
    perform public.refuse('DKO10', null, 'this request id already holds another request');
  end if;
  return v_r.outcome || case when v_r.outcome is null then null else '{"replayed": true}'::jsonb end;
end;
$function$
