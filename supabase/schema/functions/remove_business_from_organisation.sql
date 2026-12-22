-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remove_business_from_organisation(p_business uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_org public.organisations;
  v_pair uuid;
begin
  select o.* into v_org from public.organisations o
    join public.workspaces w on w.organisation_id = o.id
   where w.id = p_business;
  -- Who asks comes first: an owner of the head, or of the business itself. Anyone else gets one answer for every business.
  if not (public.organisation_owns(p_business) or public.organisation_owns(v_org.head_workspace_id)) then
    raise exception 'only an owner of this business may do this' using errcode = 'DKN01';
  end if;
  if v_org.id is null then
    raise exception 'this business is in no organisation' using errcode = '22023';
  end if;
  select pair_id into v_pair from public.workspaces where id = v_org.head_workspace_id;
  if p_business = v_org.head_workspace_id
     or (v_pair is not null and p_business in (select id from public.workspaces where pair_id = v_pair)) then
    -- the head and its twin leave last, by an owner of the head
    perform public.organisation_owner_check(v_org.head_workspace_id);
    if exists (select 1 from public.workspaces w
                where w.organisation_id = v_org.id and w.id <> v_org.head_workspace_id
                  and (v_pair is null or w.pair_id is distinct from v_pair)) then
      raise exception 'the head leaves last' using errcode = '22023';
    end if;
    perform public.organisation_place(v_org.head_workspace_id, null);
    delete from public.organisations where id = v_org.id;
    return;
  end if;
  perform public.organisation_place(p_business, null);
end;
$function$
