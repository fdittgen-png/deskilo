-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_person(p_workspace_id uuid, p_me uuid, p_member_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if coalesce(p_member_id, p_me) <> p_me
     and not (public.has_permission(p_workspace_id, 'manageMembers')
              and exists (select 1 from public.members m
                           where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'active')) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such person');
  end if;
  return coalesce(p_member_id, p_me);
end;
$function$
