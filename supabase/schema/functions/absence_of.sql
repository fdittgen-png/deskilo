-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_of(p_workspace_id uuid, p_me uuid, p_absence_id uuid)
 RETURNS member_absences
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  if a.id is null or (a.member_id <> p_me and not public.has_permission(p_workspace_id, 'manageMembers')) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  return a;
end;
$function$
