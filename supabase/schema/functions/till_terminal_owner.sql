-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.till_terminal_owner(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_me uuid;
begin
  v_me := public.command_actor(p_workspace_id, 'workspaceSettings', 'counterEmbeddedTerminal',
    'only the owner connects, approves or removes a till board', 'till boards are off in this business');
  if not public.is_owner_of(p_workspace_id) then
    raise exception 'only the owner connects, approves or removes a till board' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$function$
