-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.absence_sessions_v1(p_workspace_id uuid, p_absence_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_people boolean := public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'manageServices');
  v_ends timestamptz;
  v_reader text;
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  v_reader := public.absence_reader(a, v_me);
  if a.id is null or v_reader is null then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  -- more days that are only asked for belong to the whole absence; the interval is the approved one
  v_ends := coalesce(case when v_reader = 'whole' then
                       (select (e.payload ->> 'ends_at')::timestamptz from public.events e
                         where e.id = a.event_id and e.status = 'pending') end, a.ends_at);
  return jsonb_build_object('absence_id', a.id, 'starts_at', a.starts_at, 'ends_at', v_ends, 'sessions', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', s.id,
             'what', case when s.origin = 'appointment' then 'appointment' when s.course_series_id is not null then 'course' else 'class' end,
             'service', v.name, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'practitioner_id', l.practitioner_id,
             'role', l.role, 'lead', l.position = 0,
             'other_teacher', exists (select 1 from public.session_leaders o
                                       where o.session_id = s.id and o.practitioner_id <> l.practitioner_id and o.role = 'teacher'
                                         and isempty(public.session_practitioner_absent(s.workspace_id, o.practitioner_id,
                                                                                      tstzrange(s.starts_at, s.ends_at, '[)')))),
             'booked', b.count, 'people', case when v_people then b.people end) order by s.starts_at, s.id), '[]'::jsonb)
      from public.absence_leads(p_workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l
      join public.sessions s on s.id = l.session_id
      join public.services v on v.id = s.service_id
      cross join lateral (
        select count(*) as count, coalesce(jsonb_agg(jsonb_build_object('booking_id', k.id, 'member_id', k.member_id, 'person',
                 coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')) order by k.id), '[]'::jsonb) as people
          from public.session_bookings k join public.members m on m.id = k.member_id
         where k.session_id = s.id and k.state in ('booked', 'held')) b
     where a.state in ('requested', 'approved', 'in_force')));
end;
$function$
