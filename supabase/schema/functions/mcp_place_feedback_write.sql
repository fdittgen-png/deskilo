-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.mcp_place_feedback_write(p_workspace uuid, p_operation text, p_args jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text := p_args->>'kind';
  v_id uuid := public.mcp_uuid_arg(p_args, 'resource_id');
  v_member public.members;
  v_stars integer;
begin
  if v_kind is null or v_kind not in ('seat', 'desk', 'office', 'level') then
    raise exception using errcode = '22023', message = 'kind';
  end if;
  v_member := public.place_feedback_member(p_workspace, v_kind, v_id);
  if p_operation = 'set_favorite' then
    if coalesce((p_args->>'favorite')::boolean, true) then
      insert into public.resource_favorites (workspace_id, member_id, kind, resource_id)
      values (p_workspace, v_member.id, v_kind, v_id)
      on conflict (member_id, kind, resource_id) do nothing;
    else
      delete from public.resource_favorites
       where member_id = v_member.id and kind = v_kind and resource_id = v_id;
    end if;
  else
    if coalesce((p_args->>'clear')::boolean, false) then
      delete from public.resource_ratings
       where member_id = v_member.id and kind = v_kind and resource_id = v_id;
    else
      if p_args->>'stars' is null then
        raise exception using errcode = '22023', message = 'stars';
      end if;
      v_stars := (p_args->>'stars')::integer;
      if v_stars not between 0 and 5 then
        raise exception using errcode = '22023', message = 'stars';
      end if;
      insert into public.resource_ratings (workspace_id, member_id, kind, resource_id, stars)
      values (p_workspace, v_member.id, v_kind, v_id, v_stars)
      on conflict (member_id, kind, resource_id) do update set stars = excluded.stars;
    end if;
  end if;
  return public.place_rating_summary(p_workspace, v_kind, v_id, v_member.id);
end;
$function$
