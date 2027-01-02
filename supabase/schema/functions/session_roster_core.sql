-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_roster_core(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  -- who sees what a place costs and what paid it: whoever manages the billing or the services, never an assistant
  v_money boolean := not public.mcp_is_delegated() and (public.has_permission(p_workspace_id, 'manageBilling')
                                                        or public.has_permission(p_workspace_id, 'manageServices'));
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or (v_s.state not in ('scheduled', 'completed')
       and not (v_money and v_s.state = 'cancelled' and public.session_cancelled_owed(p_workspace_id, v_s.id) <> '{}'::jsonb)) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object(
    'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'state', v_s.state,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'practitioner', (select p.display_name from public.session_practitioners p where p.id = v_s.practitioner_id),
    'leaders', public.session_leaders_json(v_s.id),
    'room', (select r.name from public.session_rooms r where r.id = v_s.room_id),
    'capacity', v_s.capacity,
    'closes_at', v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
               'booking_id', b.id, 'member_id', b.member_id,
               'person', public.session_person_name(m),
               'state', b.state, 'checked_in_at', b.checked_in_at, 'checked_in_via', b.checked_in_via)
             || case when v_money then public.session_place_payment(b.id) else '{}'::jsonb end
             order by public.session_person_name(m), b.id)
        from public.session_bookings b join public.members m on m.id = b.member_id
       where b.workspace_id = p_workspace_id and b.session_id = v_s.id
         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb))
    || case when v_money then public.session_course_owed(p_workspace_id, v_s.id) || public.session_cancelled_owed(p_workspace_id, v_s.id) else '{}'::jsonb end;
end;
$function$
