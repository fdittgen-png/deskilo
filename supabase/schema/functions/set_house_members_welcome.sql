-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_house_members_welcome(p_house uuid, p_on boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_org uuid;
begin
  if auth.uid() is null or public.mcp_is_delegated() then
    raise exception 'only an owner of this business may do this' using errcode = '42501';
  end if;
  perform public.organisation_owner_check(p_house);
  select w.organisation_id into v_org from public.workspaces w where w.id = p_house;
  if v_org is null then
    raise exception 'this business is in no organisation' using errcode = '22023';
  end if;
  perform public.organisation_feature_check(p_house);
  update public.organisations o
     set welcoming_houses = case when coalesce(p_on, false)
           then array(select distinct x from unnest(o.welcoming_houses || p_house) x order by x)
           else array_remove(o.welcoming_houses, p_house) end
   where o.id = v_org
     and (p_house = any (o.welcoming_houses)) is distinct from coalesce(p_on, false);
end;
$function$
