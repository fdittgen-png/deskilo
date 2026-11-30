-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.workspace_template_grantees(p_template_id uuid)
 RETURNS SETOF text
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a template sees who it was shared with';
  end if;
  return query
    select g.grantee_email from public.workspace_template_grants g
     where g.template_id = p_template_id
     order by g.grantee_email;
end $function$
