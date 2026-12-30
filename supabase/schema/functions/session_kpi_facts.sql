-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_kpi_facts(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(session_id uuid, service_id uuid, room_id uuid, starts_at timestamp with time zone, ends_at timestamp with time zone, weekday integer, hour integer, teachers uuid[], offered integer, taken integer, came integer, not_come integer, attendance_open integer, late_not_refilled integer, waiting integer, people uuid[])
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  with held as materialized (
    select s.id, s.service_id, s.room_id, s.starts_at, s.ends_at, s.capacity,
           s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC') as local_start
      from public.sessions s join public.workspaces w on w.id = s.workspace_id
     where s.workspace_id = p_workspace_id and s.starts_at >= p_from and s.starts_at < p_to and s.origin <> 'appointment'
       and (s.state = 'completed' or (s.state = 'scheduled' and s.ends_at <= public.business_now(p_workspace_id)))
  ), booked as materialized (
    select b.id, b.session_id, b.member_id, b.state, b.cancelled_at, coalesce(b.happened_at, b.created_datetime) as happened,
           case when b.state in ('booked', 'held', 'attended', 'no_show') then 'standing'
                when b.state = 'waiting' then 'waiting'
                when b.state <> 'cancelled' then null
                when b.cancelled_late then 'late'
                when b.cancelled_at < h.starts_at or coalesce(b.happened_at, b.created_datetime) >= h.starts_at then null
                when b.cancel_deadline is null then 'waiting'
                when b.cancelled_side = 'business' then 'standing' end as part
      from held h join public.session_bookings b on b.workspace_id = p_workspace_id and b.session_id = h.id
  ), moved_up as (
    -- the cancellation that made room, and who got the place
    select r.outcome ->> 'promoted' as booking_id, min(c.cancelled_at) as at
      from booked c join public.session_requests r
        on r.workspace_id = p_workspace_id and r.operation = 'cancel' and r.outcome ->> 'booking_id' = c.id::text
     where c.state = 'cancelled' and r.outcome ->> 'promoted' is not null
     group by 1
  ), steps as (
    -- a late cancellation leaves a place, a place given takes one back; of the places given only those still in the count
    select b.session_id, b.cancelled_at as at, 1 as step from booked b where b.part = 'late'
    union all
    select b.session_id, coalesce(m.at, b.happened), -1
      from booked b left join moved_up m on m.booking_id = b.id::text where b.part in ('standing', 'late')
  ), running as (
    -- of one moment the cancellation comes first: who moves up does so in the same moment
    select x.session_id, x.step, sum(x.step) over (partition by x.session_id order by x.at, x.step desc rows unbounded preceding) as level
      from steps x
  ), left_empty as (
    -- what is left of the late cancellations when each place given took one back if there was one
    select r.session_id, sum(r.step) - least(0, min(r.level)) as places from running r group by 1
  )
  select h.id, h.service_id, h.room_id, h.starts_at, h.ends_at, extract(isodow from h.local_start)::int, extract(hour from h.local_start)::int,
         array(select g.practitioner_id from public.session_given_by(h.id) g order by g.position),
         h.capacity, c.standing + l.late, c.came, c.not_come, c.attendance_open, l.late, c.waiting, c.people
    from held h
    join (
      select x.id as session_id, count(*) filter (where b.part = 'standing')::int as standing,
             count(*) filter (where b.state = 'attended')::int as came,
             count(*) filter (where b.state = 'no_show')::int as not_come,
             count(*) filter (where b.state in ('booked', 'held'))::int as attendance_open,
             count(*) filter (where b.part = 'waiting')::int as waiting,
             coalesce(array_agg(distinct b.member_id) filter (where b.part is not null), '{}') as people
        from held x left join booked b on b.session_id = x.id group by x.id) c on c.session_id = h.id
    left join left_empty e on e.session_id = h.id
    cross join lateral (select least(coalesce(e.places, 0), greatest(h.capacity - c.standing, 0))::int as late) l
$function$
