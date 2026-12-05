-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.command_request_begin(p_workspace_id uuid, p_request_id uuid, p_command text, p_digest text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_r public.command_request;
begin
  if p_request_id is null then
    perform public.refuse('DKG11', '{"field": "request_id", "reason": "missing"}'::jsonb, 'a request id is required');
  end if;
  insert into public.command_request (workspace_id, request_id, command, digest)
  values (p_workspace_id, p_request_id, p_command, p_digest)
  on conflict (workspace_id, request_id) do nothing;
  select * into v_r from public.command_request r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id for update;
  if v_r.command <> p_command or v_r.digest <> p_digest then
    perform public.refuse('DKG30', null, 'this request id already holds another request');
  end if;
  return v_r.outcome || case when v_r.outcome is null then null else '{"replayed": true}'::jsonb end;
end;
$function$
