-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.counter_board_session_of_till(p_workspace_id uuid, p_till_id uuid, p_session_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
begin
  if p_till_id is null or p_session_id is null or not exists (
       select 1 from public.counter_till_sessions s
        where s.id = p_session_id and s.workspace_id = p_workspace_id and s.till_id = p_till_id) then
    raise exception 'not a session of this business' using errcode = 'DKL12', detail = jsonb_build_object('reason', 'session_unknown')::text;
  end if;
end;
$function$
