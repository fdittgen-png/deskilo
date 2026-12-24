-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_caller(p_workspace_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := (select m.id from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
begin
  if v_me is null then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not a member of this business');
  end if;
  if not public.feature_effective(p_workspace_id, 'memberAbsences') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the absences are off');
  end if;
  return v_me;
end;
$function$
