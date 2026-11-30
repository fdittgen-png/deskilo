-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.my_favorites(p_workspace uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  begin
    v_member := public.my_active_member(p_workspace);
  exception when others then
    raise exception 'not a member of this workspace';
  end;
  if not public.feature_effective(p_workspace, 'placeFeedback')
     or not public.has_permission(p_workspace, 'makeReservations') then
    return '[]'::jsonb;
  end if;
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'kind', f.kind,
             'resource_id', f.resource_id,
             'label', public.mcp_place_label(
               case f.kind when 'seat' then f.resource_id end,
               case f.kind when 'desk' then f.resource_id end,
               case f.kind when 'office' then f.resource_id end,
               case f.kind when 'level' then f.resource_id end),
             'rating', public.place_rating_summary(p_workspace, f.kind, f.resource_id, v_member.id))
           order by f.created_datetime)
      from public.resource_favorites f
     where f.member_id = v_member.id and f.workspace_id = p_workspace
       and (case f.kind
              when 'seat' then exists (select 1 from public.seats x where x.id = f.resource_id
                                         and public.desk_room_visible(x.desk_id))
              when 'desk' then exists (select 1 from public.desks x where x.id = f.resource_id
                                         and public.room_visible(x.office_id))
              when 'office' then exists (select 1 from public.offices x where x.id = f.resource_id
                                           and public.room_visible(x.id))
              else exists (select 1 from public.levels x where x.id = f.resource_id
                             and (x.kind = 'own' or public.level_visible(x.id))) end)
  ), '[]'::jsonb);
end;
$function$
