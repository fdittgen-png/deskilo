-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_my_day_v1(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_mine boolean DEFAULT true)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 14) then
    perform public.refuse('DKO14', '{"reason": "span"}'::jsonb, 'a day list covers at most fourteen days');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'state', s.state,
             'service', sv.name, 'practitioner', p.display_name, 'room', r.name, 'capacity', s.capacity,
             'booked', (select count(*) from public.session_bookings b
                         where b.session_id = s.id and b.state in ('booked', 'held', 'attended', 'no_show')),
             'attended', (select count(*) from public.session_bookings b
                           where b.session_id = s.id and b.state = 'attended'))
           order by s.starts_at, s.id)
      from public.sessions s
      join public.services sv on sv.id = s.service_id
      join public.session_practitioners p on p.id = s.practitioner_id
      left join public.session_rooms r on r.id = s.room_id
     where s.workspace_id = p_workspace_id and s.state in ('scheduled', 'completed')
       and s.starts_at < p_to and s.ends_at > p_from
       and (not coalesce(p_mine, true) or p.member_id = v_me)), '[]'::jsonb);
end;
$function$
