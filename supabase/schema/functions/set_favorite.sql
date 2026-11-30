-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.set_favorite(p_workspace uuid, p_kind text, p_resource uuid, p_on boolean DEFAULT true)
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
  if coalesce(p_on, true) then
    insert into public.resource_favorites (workspace_id, member_id, kind, resource_id)
    values (p_workspace, v_member.id, p_kind, p_resource)
    on conflict (member_id, kind, resource_id) do nothing;
  else
    delete from public.resource_favorites
     where member_id = v_member.id and kind = p_kind and resource_id = p_resource;
  end if;
  return public.place_rating_summary(p_workspace, p_kind, p_resource, v_member.id);
end;
$function$
