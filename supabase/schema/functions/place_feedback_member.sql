-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_feedback_member(p_workspace uuid, p_kind text, p_resource uuid)
 RETURNS members
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_found boolean;
begin
  if auth.uid() is null then raise exception 'not authenticated'; end if;
  begin
    v_member := public.my_active_member(p_workspace);
  exception when others then
    raise exception 'not a member of this workspace';
  end;
  if v_member.id is null or v_member.is_kiosk then
    raise exception 'not a member of this workspace';
  end if;
  if not public.feature_effective(p_workspace, 'placeFeedback') then
    raise exception 'favourites and ratings are off in this workspace';
  end if;
  if not public.has_permission(p_workspace, 'makeReservations') then
    raise exception 'not allowed to use reservations';
  end if;
  v_found := case p_kind
    when 'seat' then exists (select 1 from public.seats x where x.id = p_resource and x.workspace_id = p_workspace)
    when 'desk' then exists (select 1 from public.desks x where x.id = p_resource and x.workspace_id = p_workspace)
    when 'office' then exists (select 1 from public.offices x where x.id = p_resource and x.workspace_id = p_workspace)
    when 'level' then exists (select 1 from public.levels x where x.id = p_resource and x.workspace_id = p_workspace)
    when 'service' then exists (select 1 from public.services x where x.id = p_resource and x.workspace_id = p_workspace)
    when 'accessory' then exists (select 1 from public.accessories x where x.id = p_resource and x.workspace_id = p_workspace)
    else false end;
  if not coalesce(v_found, false) then raise exception 'unknown place'; end if;
  return v_member;
end;
$function$
