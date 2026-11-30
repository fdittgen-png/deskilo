-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.place_feedback_of(p_workspace uuid, p_kind text, p_ids uuid[])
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
    return '{}'::jsonb;
  end if;
  return coalesce((
    select jsonb_object_agg(i::text, public.place_rating_summary(p_workspace, p_kind, i, v_member.id))
      from unnest(coalesce(p_ids, '{}'::uuid[])) i), '{}'::jsonb);
end;
$function$
