-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.add_business_to_organisation(p_organisation uuid, p_business uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_head uuid;
begin
  select head_workspace_id into v_head from public.organisations where id = p_organisation;
  perform public.organisation_owner_check(v_head);
  perform public.organisation_feature_check(v_head);
  perform public.organisation_owner_check(p_business);
  if (select organisation_id from public.workspaces where id = p_business) is not null then
    raise exception 'this business is already in an organisation' using errcode = '22023';
  end if;
  perform public.organisation_place(p_business, p_organisation);
end;
$function$
