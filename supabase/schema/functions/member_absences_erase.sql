-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_absences_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.absence_unask(a.id, p_member)
     from public.member_absences a where a.workspace_id = p_workspace_id and a.member_id = p_member;
  delete from public.member_absences where workspace_id = p_workspace_id and member_id = p_member;
  delete from public.command_request
   where workspace_id = p_workspace_id and outcome ->> 'member_id' = p_member::text
     and command in ('absence_request', 'absence_withdraw', 'absence_report', 'absence_extend', 'absence_return');
end;
$function$
