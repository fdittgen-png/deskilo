-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_note_write_v1(p_workspace_id uuid, p_session_id uuid, p_note text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_note text := btrim(coalesce(p_note, ''));
begin
  v_s := public.session_note_session(p_workspace_id, p_session_id);
  if char_length(v_note) > 500 then
    perform public.refuse('DKO14', '{"reason": "note"}'::jsonb, 'the note is longer than 500 characters');
  end if;
  if v_note = '' then
    delete from public.session_notes n where n.workspace_id = p_workspace_id and n.session_id = v_s.id;
  else
    insert into public.session_notes (workspace_id, session_id, body) values (p_workspace_id, v_s.id, v_note)
    on conflict (workspace_id, session_id) do update set body = excluded.body;
  end if;
  return public.session_note_answer(p_workspace_id, v_s.id);
end;
$function$
