-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_rating(p_workspace uuid, p_kind text, p_resource uuid, p_stars integer)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
begin
  perform public.mcp_require_native();
  v_member := public.place_feedback_member(p_workspace, p_kind, p_resource);
  if p_stars is not null and p_stars not between 0 and 5 then
    raise exception 'a rating is from 0 to 5 stars';
  end if;
  if p_stars is null then
    delete from public.resource_ratings
     where member_id = v_member.id and kind = p_kind and resource_id = p_resource;
  else
    insert into public.resource_ratings (workspace_id, member_id, kind, resource_id, stars)
    values (p_workspace, v_member.id, p_kind, p_resource, p_stars)
    on conflict (member_id, kind, resource_id) do update set stars = excluded.stars;
  end if;
  return public.place_rating_summary(p_workspace, p_kind, p_resource, v_member.id);
end;
$function$
