-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_workspace_environment(p_workspace_id uuid, p_environment text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.has_permission(p_workspace_id, 'manageConfiguration') then
    raise exception 'only owners may change the environment' using errcode = 'DKN01';
  end if;
  if p_environment not in ('dev', 'prod') then
    raise exception 'unknown environment %', p_environment;
  end if;
  update public.workspaces set environment = p_environment
    where id = p_workspace_id;
end;
$function$
