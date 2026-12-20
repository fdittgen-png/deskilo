-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_note_session(p_workspace_id uuid, p_session_id uuid)
 RETURNS sessions
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_any boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
  select s.* into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or v_s.state not in ('scheduled', 'completed') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  if not v_any and not exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.id = v_s.practitioner_id
                                  and p.member_id = public.session_caller_member(p_workspace_id)) then
    perform public.refuse('DKO14', '{"reason": "not_assigned"}'::jsonb, 'this session is another practitioner''s');
  end if;
  return v_s;
end;
$function$
