-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_after_json(p_lease premises_leases, p_left jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
declare
  v_tz text := (select coalesce(nullif(w.timezone, ''), 'UTC') from public.workspaces w where w.id = p_lease.workspace_id);
  v_today date := public.workspace_today(p_lease.workspace_id);
  v_kinds text[];
  v_ids uuid[];
  v_lasts date[];
  v_classes jsonb[];
  v_bookings jsonb[];
  v_weekly jsonb[];
begin
  select array_agg(g.kind order by g.id), array_agg(g.id order by g.id), array_agg(g.last order by g.id) into v_kinds, v_ids, v_lasts
    from (select n.kind, n.id, min(n.last) as last
            from (select x.kind, x.id, x.last from jsonb_to_recordset(p_left) as x(kind text, id uuid, last date)
                  union all
                  -- a place whose time had not come when the lease ends is missing from the day it was to come
                  select p.kind, p.place_id, greatest(least(p.covered_to, p_lease.effective_end), p.covered_from - 1)
                    from public.lease_places p
                   where p_left is null and p.lease_id = p_lease.id and p_lease.status <> 'draft'
                     and num_nonnulls(p.covered_to, p_lease.effective_end) > 0) n
           group by n.kind, n.id) g;

  if v_ids is not null then
    with ended as (
      select * from unnest(v_ids, v_lasts) as u(id, last)
    ), standing as materialized (
      select s.*, e.last from public.lease_places_standing(p_lease.workspace_id, v_kinds, v_ids,
               greatest(public.business_now(p_lease.workspace_id), ((select min(m.last) from ended m) + 1)::timestamp at time zone v_tz), null) s
        join ended e on e.id = s.place_id and s.ends_at > (e.last + 1)::timestamp at time zone v_tz
    ), covered as materialized (
      select i.inner_ids, public.lease_days_covered(p_lease, i.inner_ids) as days from (select distinct s.inner_ids from standing s) i
    ), lost as (
      -- a thing that meets two of the places is one thing
      select distinct on (s.what, s.what_id) s.what, s.what_id, s.item, s.starts_at, s.ends_at
        from standing s
        join covered c on c.inner_ids = s.inner_ids
       cross join lateral (select s.ends_at at time zone v_tz as at) e
       where not c.days @> daterange(greatest((s.starts_at at time zone v_tz)::date, s.last + 1),
                                     e.at::date - (e.at::time = '00:00')::int, '[]') -- an end at midnight is the day before
       order by s.what, s.what_id
    )
    select array_agg(l.item order by l.starts_at, l.ends_at, l.what_id) filter (where l.what = 'class'),
           array_agg(l.item order by l.starts_at, l.ends_at, l.what_id) filter (where l.what = 'booking')
      into v_classes, v_bookings from lost l;
  end if;

  if v_ids is not null and public.feature_effective(p_lease.workspace_id, 'sessions') then
    with ended as (
      select * from unnest(v_ids, v_lasts) as u(id, last)
    ), entries as materialized (
      select e.id, e.weekday, e.starts_local, e.valid_from, e.valid_until, e.course_series_id, e.room_id, r.name as room,
             r.place_kind, r.place_id, coalesce(v.name, '') as title
        from public.session_timetable_entries e
        join public.session_rooms r on r.workspace_id = e.workspace_id and r.id = e.room_id
        left join public.services v on v.workspace_id = e.workspace_id and v.id = e.service_id
       where e.workspace_id = p_lease.workspace_id and e.retired_at is null and r.place_id is not null
         and coalesce(e.valid_until, 'infinity') > (select min(m.last) from ended m)
    ), met as materialized (
      select m.*, n.last, public.lease_days_covered(p_lease, m.inner_ids) as days
        from (select array_agg(u.place_kind) as kinds, array_agg(u.place_id) as ids
                from (select distinct e.place_kind, e.place_id from entries e) u) o
       cross join lateral public.lease_places_meet(p_lease.workspace_id, v_kinds, v_ids, o.kinds, o.ids) m
        join ended n on n.id = m.place_id
    ), lost as (
      select e.id, e.title, e.room, e.place_kind, m.other_name, e.weekday, e.starts_local, min(f.day) as day
        from entries e
        join met m on m.other_id = e.place_id
       cross join lateral (select greatest(m.last + 1, e.valid_from, v_today) as day) a
       cross join lateral (select a.day + (e.weekday - extract(isodow from a.day)::int + 7) % 7 as day) b
       -- an entry without an end is followed for a year past the last change of what the leases cover: after it nothing changes
       cross join lateral (select coalesce(e.valid_until, greatest(b.day,
                             (select max(coalesce(upper(r), lower(r))) from unnest(m.days) r)) + 371) as until) c
       cross join lateral (
         select d.day from (select b.day + 7 * i as day from generate_series(0, (c.until - b.day) / 7) i) d
          where d.day <= c.until and not m.days @> d.day
            and not exists (select 1 from public.closure_days x where x.workspace_id = p_lease.workspace_id and x.day = d.day)
            and not exists (select 1 from public.session_timetable_exceptions x where x.entry_id = e.id and x.recurrence_date = d.day
                               and (x.kind = 'cancelled' or x.room_id <> e.room_id))
            and not exists (select 1 from public.sessions s where s.entry_id = e.id and s.recurrence_date = d.day and s.state = 'cancelled')
            -- the sessions of a course are all made with it: without one the course is over
            and (e.course_series_id is null or exists (select 1 from public.sessions s where s.entry_id = e.id
                   and s.recurrence_date = d.day and public.session_state_occupies(s.state)))
          order by d.day limit 1) f
       group by e.id, e.title, e.room, e.place_kind, m.other_name, e.weekday, e.starts_local
    )
    select array_agg(jsonb_build_object('title', l.title, 'room', l.room, 'kind', l.place_kind, 'place', l.other_name,
             'weekday', l.weekday, 'time', to_char(l.starts_local, 'HH24:MI'), 'from', l.day) order by l.weekday, l.starts_local, l.title, l.id)
      into v_weekly from lost l;
  end if;

  return jsonb_build_object('classes', to_jsonb(coalesce(v_classes[1:50], '{}')), 'bookings', to_jsonb(coalesce(v_bookings[1:50], '{}')),
    'weekly', to_jsonb(coalesce(v_weekly[1:50], '{}')), 'classes_total', coalesce(cardinality(v_classes), 0),
    'bookings_total', coalesce(cardinality(v_bookings), 0), 'weekly_total', coalesce(cardinality(v_weekly), 0));
end;
$function$
