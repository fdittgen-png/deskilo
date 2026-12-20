-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_note_v1(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
begin
  v_s := public.session_note_session(p_workspace_id, p_session_id);
  return public.session_note_answer(p_workspace_id, v_s.id);
end;
$function$
