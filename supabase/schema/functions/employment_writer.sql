-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.employment_writer(p_workspace_id uuid, p_member uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.command_actor(p_workspace_id, 'managePay', 'employees', 'this page is closed to you', 'this page is closed to you');
begin
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.id = p_member and m.status <> 'customer') then
    perform public.employment_closed();
  end if;
  return v_me;
end;
$function$
