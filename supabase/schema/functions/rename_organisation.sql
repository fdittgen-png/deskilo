-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.rename_organisation(p_organisation uuid, p_name text)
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
  if length(btrim(coalesce(p_name, ''))) not between 1 and 200 then
    raise exception 'an organisation needs a name' using errcode = '22023';
  end if;
  update public.organisations set name = btrim(p_name) where id = p_organisation;
end;
$function$
