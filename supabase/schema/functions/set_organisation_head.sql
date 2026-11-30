-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_organisation_head(p_organisation uuid, p_head uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  perform public.organisation_owner_check(
    (select head_workspace_id from public.organisations where id = p_organisation));
  perform public.organisation_feature_check(
    (select head_workspace_id from public.organisations where id = p_organisation));
  perform public.organisation_owner_check(p_head);
  perform public.organisation_head_check(p_head);
  if (select organisation_id from public.workspaces where id = p_head) is distinct from p_organisation then
    raise exception 'the new head is not a house of this organisation' using errcode = '22023';
  end if;
  update public.organisations set head_workspace_id = p_head where id = p_organisation;
end;
$function$
