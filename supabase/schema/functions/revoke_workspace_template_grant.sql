-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_workspace_template_grant(p_template_id uuid, p_email text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a template withdraws an invitation';
  end if;
  delete from public.workspace_template_grants
   where template_id = p_template_id
     and grantee_email = lower(trim(coalesce(p_email, '')));
end $function$
