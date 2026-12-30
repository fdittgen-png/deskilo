-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.business_next_minute(p_workspace_id uuid, p_after timestamp with time zone, p_until timestamp with time zone)
 RETURNS timestamp with time zone
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  -- What can fall due is read from the rows. An hour is looked back, because a job of the hour comes up to an hour after what it is for.
  with span as (select p_after - make_interval(hours => 1) as low, p_until as high),
  days as (select d::timestamp at time zone z as at from (select public.workspace_zone(p_workspace_id)) t(z), span,
             generate_series((low at time zone z)::date, (high at time zone z)::date, '1 day') d),
  rules as (select x.service_id, (r ->> 'min_participants')::integer as least_, make_interval(hours => (r ->> 'min_check_hours')::integer) as before
              from (select distinct s.service_id from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > low) x,
                   lateral (select public.session_booking_rules(p_workspace_id, x.service_id) offset 0) b(r)),
  due(job, at) as (
    select 'deskilo-session-attendance', s.ends_at + (select public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'))
      from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.ends_at <= high
    union all select 'deskilo-session-offers', b.offered_until from public.session_bookings b where b.workspace_id = p_workspace_id and b.state = 'offered'
    union all select 'deskilo-session-offers', s.starts_at - r.before from public.sessions s join rules r on r.service_id = s.service_id and r.least_ > 0
               where s.workspace_id = p_workspace_id and s.state = 'scheduled'
    union all select 'deskilo-session-deposit-holds', d.hold_until from public.session_deposits d where d.workspace_id = p_workspace_id and d.state = 'held'
    union all select 'deskilo-class-purchase-holds', d.hold_until from public.session_place_purchases d where d.workspace_id = p_workspace_id and d.state = 'held'
    union all select 'deskilo-session-join-requests', r.lapses_at from public.session_join_requests r where r.workspace_id = p_workspace_id and r.state = 'requested'
    union all select 'deskilo-session-notices', n.due_at from public.session_notices n where n.workspace_id = p_workspace_id and n.state = 'queued'
    union all select 'deskilo-session-notices', s.starts_at - (select make_interval(mins => (public.setting_value(p_workspace_id, 'sessions.reminder_lead_minutes') #>> '{}')::integer))
                from public.sessions s, span where s.workspace_id = p_workspace_id and s.state = 'scheduled' and s.starts_at > low
    union all select 'deskilo-session-room-hire', x.ends_at from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.state = 'reserved'
    -- with a new day: the timetable grows by one, a month of hire is over, a count falls due, a pass comes near its end
    union all select j.job, d.at from days d, public.business_minute_jobs() j where j.every = 60 or j.job = 'deskilo-session-notices')
  select min(m.at) from due d join public.business_minute_jobs() j on j.job = d.job, span, lateral (select public.business_minute_on(d.at, j.every, j.minute)) m(at)
   where d.at > low and d.at <= high and m.at > p_after and m.at <= p_until
$function$
