-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.send_workspace_application_message(p_event_id uuid, p_body text, p_expected_account uuid DEFAULT NULL::uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare v_workspace uuid;
begin
  perform public.mcp_require_native();
  if p_expected_account is not null and p_expected_account is distinct from auth.uid() then raise exception 'account changed'; end if;
  if not public.can_discuss_workspace_application(p_event_id) then raise exception 'application unavailable'; end if;
  if p_body is null or char_length(btrim(p_body)) not between 1 and 4000 then raise exception 'invalid message'; end if;
  select workspace_id into strict v_workspace from public.events where id=p_event_id;
  insert into public.workspace_application_messages(workspace_id,event_id,author_user_id,body)
    values(v_workspace,p_event_id,auth.uid(),btrim(p_body));
end;
$function$
