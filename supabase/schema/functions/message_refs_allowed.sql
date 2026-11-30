-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.message_refs_allowed(p_body text, p_users uuid[])
 RETURNS boolean
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
begin
  for v_ws in select unnest(public.message_body_workspaces(p_body)) loop
    if exists (
      select 1 from unnest(p_users) u(uid)
       where uid is null
          or not exists (
            select 1 from public.members m
             where m.workspace_id = v_ws and m.user_id = uid and m.status = 'active')
    ) then
      return false;
    end if;
  end loop;
  return true;
end;
$function$
