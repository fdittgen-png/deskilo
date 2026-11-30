-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_feedback_check(p_workspace uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  if not (public.is_member_of(p_workspace)
          or exists (select 1 from public.workspaces w
                      where w.id = p_workspace and w.visibility_set_at is not null)) then
    raise exception 'unknown workspace';
  end if;
end;
$function$
