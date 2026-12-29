-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.remote_link_mine(p_link_id uuid, p_agrees boolean, p_feature boolean)
 RETURNS remote_business_links
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  l public.remote_business_links;
begin
  select * into l from public.remote_business_links where link_id = p_link_id for update;
  if l.link_id is null or not public.is_member_of(l.workspace_id) then
    raise exception 'unknown link' using errcode = 'DKU04';
  end if;
  perform public.remote_link_actor(l.workspace_id, l.side, p_agrees, p_feature);
  return l;
end;
$function$
