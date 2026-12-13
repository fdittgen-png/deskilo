-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_notice_chooser(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member uuid;
begin
  if public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'a person chooses their own notices');
  end if;
  if not public.feature_effective(p_workspace_id, 'sessionNotices') then
    perform public.refuse('DKN01', '{"feature": "sessionNotices"}'::jsonb, 'session notices are off in this business');
  end if;
  select m.id into v_member from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_member is null then
    perform public.refuse('DKN01', null, 'only a member of this business chooses its notices');
  end if;
  return v_member;
end;
$function$
