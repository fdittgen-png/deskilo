-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employee_bank_erase(p_workspace_id uuid, p_member uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member for update;
  perform set_config('deskilo.employee_bank_erase', p_member::text, true);
  delete from public.employee_bank_revisions where workspace_id = p_workspace_id and member_id = p_member;
  perform set_config('deskilo.employee_bank_erase', '', true);
  perform public.request_answers_erase(p_workspace_id, array['employee_bank_save'], p_member);
end;
$function$
