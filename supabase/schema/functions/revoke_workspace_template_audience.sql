-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.revoke_workspace_template_audience(p_template_id uuid, p_audience_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if not public.owns_workspace_template(p_template_id) then
    raise exception 'only the owner of a configuration withdraws it' using errcode = 'DKN01';
  end if;
  delete from public.workspace_template_audiences where template_id = p_template_id and id = p_audience_id;
end;
$function$
