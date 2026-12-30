-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_note_answer(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('session_id', p_session_id, 'note', n.body,
           'written_by', case when n.id is not null then public.account_display_name(n.modified_by_user) end,
           'written_at', coalesce(n.happened_at, n.modified_datetime))
    from (select 1) one
    left join public.session_notes n on n.workspace_id = p_workspace_id and n.session_id = p_session_id
$function$
