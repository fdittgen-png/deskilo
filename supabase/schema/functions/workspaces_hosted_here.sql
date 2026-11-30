-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspaces_hosted_here()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not exists (select 1 from public.installation_identity
                  where 'workspace_host' = any (roles)) then
    raise exception 'this installation is a personal home and hosts no workspace'
      using errcode = 'DKR01',
            hint = 'operator_set_installation_roles adds workspace_host to an installation that should host workspaces';
  end if;
  return new;
end;
$function$
