-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.leave_workspace(p_workspace_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  -- a stranger, or who left before, changes nothing here and is told nothing
  if not exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status <> 'exited') then
    return;
  end if;
  perform public.rest_lets_person(p_workspace_id);
  update public.members set status = 'exited'
  where workspace_id = p_workspace_id and user_id = auth.uid();
  perform set_config('deskilo.rest_lets', '', true);
end;
$function$
