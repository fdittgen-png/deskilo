-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one new function to read, and one new key in what a notice and a saved lease answer, which an app of the last release does
-- not read. Its move of a floor to a site is refused, as for any other reason, when two leases would then cover the floor)
--
-- How the places of a lease are used, and what stands on them when they are no longer the business's.
--
--   * lease_places_use_v1 answers one week of a lease: for every place it covers then, whether it can be booked, the class rooms
--     on it, the classes and the bookings, and whether it stood empty. With it, under after, what ends with the lease.
--   * give_lease_notice_v1 answers the same after, also when the notice waits for a decision: then for the end that was asked.
--   * save_premises_lease_v1 answers after when a running lease gives a place back, wholly or for some days, in this save.
--
-- after is {classes, bookings, weekly, classes_total, bookings_total, weekly_total}. Each list holds its first 50 by time and
-- its total counts all. A class is {title, room, kind, place, starts_at, ends_at}, a booking {kind, place, starts_at, ends_at},
-- a weekly class {title, room, kind, place, weekday, time, from}. The bookings say nothing about who booked, and the classes
-- nothing about who gives them or who comes: whoever reads a lease has a right to the finances, not to the people.
--
-- Nothing is cancelled, moved or told to anybody, and no booking is locked. A floor that two running leases would cover at
-- another site stays where it is: the change is refused as a lease would be (DKG11), and whoever may not read the leases is told
-- so without the lease, its places and its lessor.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── what stands on a place ──────────────────────────────────────────────────────────────────────────────

-- Which of the other places are one of the places, lie in it or lie around it. within says that the other place is the place or
-- lies in it; inner_ids is the inner one of the two with all it is part of. Each place is looked up on the plan once, however
-- often it is named.
create function public.lease_places_meet(p_workspace_id uuid, p_kinds text[], p_ids uuid[], p_other_kinds text[], p_other_ids uuid[])
returns table (place_id uuid, other_id uuid, other_name text, within boolean, inner_ids uuid[])
language sql stable security definer set search_path = '' as $fn$
  with named as materialized (
    select n.id, coalesce(x.ids, array[n.id]) as ids, x.names[cardinality(x.names)] as name
      from (select * from unnest(p_kinds, p_ids) as a(kind, id) union select * from unnest(p_other_kinds, p_other_ids) as b(kind, id)) n
     cross join lateral public.lease_place_spot(p_workspace_id, n.kind, n.id) x
  )
  select a.id, b.id, b.name, a.id = any(b.ids), case when a.id = any(b.ids) then b.ids else a.ids end
    from named a
    join named b on a.id = any(b.ids) or b.id = any(a.ids)
   where a.id = any(p_ids) and b.id = any(p_other_ids);
$fn$;
revoke execute on function public.lease_places_meet(uuid, text[], uuid[], text[], uuid[]) from public, anon, authenticated;

-- The classes and the bookings on, in or around the places between two moments (p_to null: from p_from on), once for every
-- place they meet. item is what a reader of the lease is told of one. A class counts from its start to its end, without the
-- time kept free around it. The reservation of a class room is a booking of its place. A function that is off gives nothing.
create function public.lease_places_standing(p_workspace_id uuid, p_kinds text[], p_ids uuid[], p_from timestamptz, p_to timestamptz)
returns table (place_id uuid, inner_ids uuid[], what text, what_id uuid, item jsonb, starts_at timestamptz, ends_at timestamptz)
language sql stable security definer set search_path = '' as $fn$
  with things as materialized (
    select 'class' as what, s.id, jsonb_build_object('title', coalesce(v.name, ''), 'room', r.name) as item,
           r.place_kind as kind, r.place_id as at_id, s.starts_at, s.ends_at
      from public.sessions s
      join public.session_rooms r on r.workspace_id = s.workspace_id and r.id = s.room_id
      left join public.services v on v.workspace_id = s.workspace_id and v.id = s.service_id
     where s.workspace_id = p_workspace_id and r.place_id is not null and public.session_state_occupies(s.state)
       and s.ends_at > p_from and s.starts_at < coalesce(p_to, 'infinity')
       and public.feature_effective(p_workspace_id, 'sessions')
    union all
    select 'booking', x.id, '{}', r.place_kind, r.place_id, x.starts_at, x.ends_at
      from public.session_room_reservations x
      join public.session_rooms r on r.workspace_id = x.workspace_id and r.id = x.room_id
     where x.workspace_id = p_workspace_id and r.place_id is not null and x.state in ('requested', 'reserved')
       and x.ends_at > p_from and x.starts_at < coalesce(p_to, 'infinity')
       and public.feature_effective(p_workspace_id, 'sessions')
    union all
    select 'booking', b.id, '{}',
           case when b.seat_id is not null then 'seat' when b.desk_id is not null then 'desk' when b.office_id is not null then 'office' else 'level' end,
           coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id), b.starts_at, b.ends_at
      from public.reservations b
     where b.workspace_id = p_workspace_id and b.status in ('reserved', 'checked_in')
       and b.ends_at > p_from and b.starts_at < coalesce(p_to, 'infinity')
       and public.feature_effective(p_workspace_id, 'placeBooking')
  )
  select m.place_id, m.inner_ids, t.what, t.id, t.item || jsonb_build_object('kind', t.kind, 'place', m.other_name,
         'starts_at', t.starts_at, 'ends_at', t.ends_at), t.starts_at, t.ends_at
    from (select array_agg(u.kind) as kinds, array_agg(u.at_id) as ids from (select distinct h.kind, h.at_id from things h) u) o
   cross join lateral public.lease_places_meet(p_workspace_id, p_kinds, p_ids, o.kinds, o.ids) m
    join things t on t.at_id = m.other_id;
$fn$;
revoke execute on function public.lease_places_standing(uuid, text[], uuid[], timestamptz, timestamptz) from public, anon, authenticated;

-- ── what ends with it ───────────────────────────────────────────────────────────────────────────────────

-- The days on which the business has a place by a lease that runs or ran, the place named with all it is part of (p_ids).
-- p_lease counts as it is given, not as it is stored, so that an end that is only asked for can be tried. A draft has nothing.
create function public.lease_days_covered(p_lease public.premises_leases, p_ids uuid[])
returns datemultirange language sql stable security definer set search_path = '' as $fn$
  select coalesce(range_agg(daterange(p.covered_from, e.last, '[]')), '{}')
    from public.premises_leases l
    join public.lease_places p on p.lease_id = l.id
   cross join lateral (select least(p.covered_to, case when l.id = p_lease.id then p_lease.effective_end else l.effective_end end) as last) e
   where l.workspace_id = p_lease.workspace_id and l.status <> 'draft' and p.place_id = any(p_ids)
     and p.covered_from <= coalesce(e.last, 'infinity');
$fn$;
revoke execute on function public.lease_days_covered(public.premises_leases, uuid[]) from public, anon, authenticated;

-- What stands on the places of a lease after their last day, the lease taken as it is given (its effective_end may be one that is
-- only asked for). p_left names other places instead of its own: a list of {kind, id, last}. Not listed: what is over by now,
-- and what stands on a place that a lease of the business still covers on all of its days after the last one.
-- A weekly class is listed once for as long as its timetable entry goes on, for its sessions are made only some weeks ahead.
create function public.lease_after_json(p_lease public.premises_leases, p_left jsonb default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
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
               greatest(now(), ((select min(m.last) from ended m) + 1)::timestamp at time zone v_tz), null) s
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
$fn$;
revoke execute on function public.lease_after_json(public.premises_leases, jsonb) from public, anon, authenticated;

-- What a running lease that was just saved no longer covers of what it covered before (p_before, as lease_places_json gave it):
-- {after: ...} for the places it gave back from today on, or {} when it gave back none. A room whose floor is taken in instead has
-- left too; what stands on it is not listed, for the floor covers it.
create function public.lease_left_json(p_lease public.premises_leases, p_before jsonb)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare v_left jsonb;
begin
  if p_lease.status = 'draft' then return '{}'; end if;
  select jsonb_agg(jsonb_build_object('kind', h.kind, 'id', h.id, 'last', lower(g.gone) - 1)) into v_left
    from (select x.kind, x.id, range_agg(daterange(x."from", x."to", '[]')) as days
            from jsonb_to_recordset(p_before) as x(kind text, id uuid, "from" date, "to" date) group by x.kind, x.id) h
    left join (select p.place_id, range_agg(daterange(p.covered_from, p.covered_to, '[]')) as days
                 from public.lease_places p where p.lease_id = p_lease.id group by p.place_id) n on n.place_id = h.id
   cross join lateral (select h.days * datemultirange(daterange(public.workspace_today(p_lease.workspace_id), null))
                              - coalesce(n.days, '{}') as gone) g
   where not isempty(g.gone);
  return case when v_left is null then '{}' else jsonb_build_object('after', public.lease_after_json(p_lease, v_left)) end;
end;
$fn$;
revoke execute on function public.lease_left_json(public.premises_leases, jsonb) from public, anon, authenticated;

-- ── one week of a lease ─────────────────────────────────────────────────────────────────────────────────

-- Whether the plan and the functions that are on let somebody book the place or something in it: a seat of a kind that is on, or
-- a table, a room or a floor that is booked as a whole. It is about the place, not about a person: who may book there, and a seat
-- that is blocked for some days, are not asked.
create function public.lease_place_bookable(p_workspace_id uuid, p_id uuid)
returns boolean language sql stable security definer set search_path = '' as $fn$
  select public.feature_effective(p_workspace_id, 'placeBooking') and exists (
    select 1
      from public.levels l
     cross join (select public.level_booking_enabled(p_workspace_id) as whole, (public.default_site(p_workspace_id)).id as site) w
     cross join lateral (select coalesce(l.site_id, w.site) as site) x
     where l.workspace_id = p_workspace_id
       and ((w.whole and l.bookable_as_whole and p_id in (l.id, x.site))
         or exists (select 1 from public.offices o where o.level_id = l.id
              and ((w.whole and o.bookable_as_whole and p_id in (o.id, l.id, x.site))
                or exists (select 1 from public.desks d where d.office_id = o.id
                     and ((w.whole and d.bookable_as_whole and p_id in (d.id, o.id, l.id, x.site))
                       or exists (select 1 from public.seats s where s.desk_id = d.id and p_id in (s.id, d.id, o.id, l.id, x.site)
                            and public.resource_kind_enabled(p_workspace_id, s.resource_kind))))))));
$fn$;
revoke execute on function public.lease_place_bookable(uuid, uuid) from public, anon, authenticated;

-- How the places of a lease are used in the week of a day (without one: this week), Monday to Sunday by the clock of the
-- business, and what ends with the lease as it stands. A place is listed for the days of the week on which it is covered, and
-- only what lies in them counts. Its lists hold the first 50 by time, its totals count all.
create function public.lease_places_use_v1(p_workspace_id uuid, p_lease_id uuid, p_on date default null)
returns jsonb language plpgsql stable security definer set search_path = '' as $fn$
declare
  l public.premises_leases;
  v_tz text; v_monday date; v_places jsonb;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  perform public.lease_actor(p_workspace_id, false);
  select * into l from public.premises_leases x where x.id = p_lease_id and x.workspace_id = p_workspace_id;
  if l.id is null then perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease'); end if;
  select coalesce(nullif(w.timezone, ''), 'UTC') into v_tz from public.workspaces w where w.id = p_workspace_id;
  v_monday := date_trunc('week', coalesce(p_on, public.workspace_today(p_workspace_id))::timestamp)::date;

  with covered as materialized (
    select p.id, p.kind, p.place_id, p.covered_from, p.covered_to, x.names, x.spot,
           greatest(p.covered_from, v_monday)::timestamp at time zone v_tz as since,
           (least(p.covered_to, l.effective_end, v_monday + 6) + 1)::timestamp at time zone v_tz as until
      from public.lease_places p
     cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) x
     where p.lease_id = l.id and greatest(p.covered_from, v_monday) <= least(p.covered_to, l.effective_end, v_monday + 6)
  ), named as materialized (
    select array_agg(c.kind) as kinds, array_agg(c.place_id) as ids from covered c
  ), standing as materialized (
    select s.* from named n
     cross join lateral public.lease_places_standing(p_workspace_id, n.kinds, n.ids, v_monday::timestamp at time zone v_tz,
                                                     (v_monday + 7)::timestamp at time zone v_tz) s
  ), rooms as materialized (
    select r.name, r.place_kind, r.place_id from public.session_rooms r
     where r.workspace_id = p_workspace_id and r.retired_at is null and r.place_id is not null
       and public.feature_effective(p_workspace_id, 'sessions')
  ), rooms_in as materialized (
    select m.place_id, array_agg(r.name order by r.name collate "C") as names
      from named n
     cross join (select array_agg(q.place_kind) as kinds, array_agg(q.place_id) as ids from rooms q) o
     cross join lateral public.lease_places_meet(p_workspace_id, n.kinds, n.ids, o.kinds, o.ids) m
      join rooms r on r.place_id = m.other_id
     where m.within group by m.place_id
  )
  select jsonb_agg(jsonb_build_object('kind', c.kind, 'id', c.place_id, 'name', c.names[cardinality(c.names)],
           'path', coalesce(to_jsonb(c.names), '[]'), 'from', c.covered_from, 'to', c.covered_to,
           'bookable', public.lease_place_bookable(p_workspace_id, c.place_id),
           'rooms', to_jsonb(coalesce(i.names, '{}')),
           'classes', to_jsonb(coalesce(t.classes[1:50], '{}')), 'bookings', to_jsonb(coalesce(t.bookings[1:50], '{}')),
           'classes_total', coalesce(cardinality(t.classes), 0), 'bookings_total', coalesce(cardinality(t.bookings), 0),
           'unused', num_nonnulls(t.classes, t.bookings) = 0)
           order by c.spot collate "C" nulls last, c.place_id, c.covered_from)
    into v_places
    from covered c
    left join rooms_in i on i.place_id = c.place_id
   cross join lateral (
      select array_agg(s.item order by s.starts_at, s.ends_at, s.what_id) filter (where s.what = 'class') as classes,
             array_agg(s.item order by s.starts_at, s.ends_at, s.what_id) filter (where s.what = 'booking') as bookings
        from standing s where s.place_id = c.place_id and s.ends_at > c.since and s.starts_at < c.until) t;

  return jsonb_build_object('lease_id', l.id, 'from', v_monday, 'to', v_monday + 6, 'places', coalesce(v_places, '[]'),
    'after', public.lease_after_json(l));
end;
$fn$;
revoke execute on function public.lease_places_use_v1(uuid, uuid, date) from public, anon;
grant execute on function public.lease_places_use_v1(uuid, uuid, date) to authenticated;

-- ── the two answers ─────────────────────────────────────────────────────────────────────────────────────

-- a running lease is saved with what stands on the places it gave back
do $patch$
declare
  v_def text;
begin
  v_def := pg_get_functiondef('public.save_premises_lease_v1(uuid, uuid, integer, jsonb, uuid)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_start date; -- the start of the lease before this change$o$, $n$  v_start date; -- the start of the lease before this change
  v_before jsonb; -- what the lease covered before this change$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$    v_start := l.starts_on;$o$, $n$    v_start := l.starts_on;
    v_before := public.lease_places_json(l.id);$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  v_result := public.premises_lease_json(l);$o$,
    $n$  v_result := public.premises_lease_json(l) || public.lease_left_json(l, v_before);$n$);
  if v_def is null then raise exception '1445: save_premises_lease_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;

-- The end of a running lease: at once, or held for a decision when the business asks for one. Both answers say what ends with it.
-- The body is that of the database before this file, with the changes of 1365 and 1428; its refusals keep their words and carry
-- a code now.
-- restates 0474: 12 of 77 lines change
CREATE OR REPLACE FUNCTION public.give_lease_notice_v1(p_workspace_id uuid, p_lease_id uuid, p_revision integer, p_notice_given_on date, p_effective_end date, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  l public.premises_leases;
  v_result jsonb;
  v_applier uuid := public.lease_apply_actor(p_workspace_id);
  v_apply boolean := v_applier is not null;
  v_event uuid;
begin
  if auth.uid() is null then perform public.refuse('DKN01', null, 'not signed in'); end if;
  if v_apply then
    v_me := v_applier;
  else
    v_me := public.lease_actor(p_workspace_id, true);
  end if;
  v_digest := md5(v_me::text || p_lease_id::text || coalesce(p_revision, 0)::text
                  || coalesce(p_notice_given_on::text, '') || coalesce(p_effective_end::text, '')
                  || btrim(coalesce(p_reason, '')));
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'lease_notice', v_digest);
  if v_done is not null then return v_done; end if;
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));

  select * into l from public.premises_leases
   where id = p_lease_id and workspace_id = p_workspace_id for update;
  if l.id is null then perform public.refuse('DKG11', '{"field": "lease", "reason": "unknown"}'::jsonb, 'unknown lease'); end if;
  if l.revision <> coalesce(p_revision, 0) then raise exception 'stale revision' using errcode = 'DK409', detail = jsonb_build_object('revision', l.revision)::text; end if;
  if l.status <> 'active' then perform public.refuse('DKG11', '{"field": "lease", "reason": "not_active"}'::jsonb, 'only an active lease is terminated'); end if;
  if p_notice_given_on is null or p_effective_end is null then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "missing"}'::jsonb, 'state the day notice was given and the day the lease ends');
  end if;
  if p_effective_end < p_notice_given_on or p_effective_end < l.starts_on then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "before_start"}'::jsonb, 'the lease cannot end before notice is given');
  end if;
  if btrim(coalesce(p_reason, '')) = '' then perform public.refuse('DKG11', '{"field": "reason", "reason": "missing"}'::jsonb, 'state why the lease ends'); end if;
  if exists (select 1 from public.lease_terms t where t.lease_id = l.id and t.effective_from > p_effective_end) then
    perform public.refuse('DKG11', '{"field": "effective_end", "reason": "before_term"}'::jsonb, 'a term starts after that end; the lease cannot end before its last term begins');
  end if;

  if not v_apply and public.lease_notice_held(p_workspace_id) then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'lease_change', 'submitted', v_me, v_me,
            jsonb_build_object('fn', 'notice', 'lease_id', l.id, 'premises', l.premises,
                               'notice_given_on', p_notice_given_on, 'effective_end', p_effective_end,
                               'reason', left(btrim(p_reason), 500), 'amount_cents', 0),
            'pending')
    returning id into v_event;
    -- the end is only asked for: what would end with it is worked out on the lease as it would then be, and nothing is written
    l.effective_end := p_effective_end;
    v_result := jsonb_build_object('pending', true, 'event_id', v_event, 'after', public.lease_after_json(l));
    return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_notice', v_digest, v_result);
  end if;
  update public.expense_schedules es
     set ends_on = least(coalesce(es.ends_on, p_effective_end), p_effective_end)
   where es.id in (select t.schedule_id from public.lease_terms t where t.lease_id = l.id);
  perform public.expense_schedule_cut(t.schedule_id, p_effective_end) from public.lease_terms t where t.lease_id = l.id;
  update public.lease_terms
     set effective_to = least(coalesce(effective_to, p_effective_end), p_effective_end)
   where lease_id = l.id and effective_from <= p_effective_end;
  update public.premises_leases
     set status = case when p_effective_end <= public.workspace_today(p_workspace_id) then 'ended' else 'notice_given' end,
         notice_given_on = p_notice_given_on, effective_end = p_effective_end,
         termination_reason = left(btrim(p_reason), 500), terminated_by_member_id = v_me,
         revision = revision + 1
   where id = l.id
  returning * into l;

  v_result := public.premises_lease_json(l) || jsonb_build_object('after', public.lease_after_json(l));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'lease_notice', v_digest, v_result);
end;
$function$;
revoke execute on function public.give_lease_notice_v1(uuid, uuid, integer, date, date, text, uuid) from public, anon;

-- ── a floor comes to another site ───────────────────────────────────────────────────────────────────────

-- Checks every running lease that has a place on one of the floors, after the floors came to another site: a floor or a room on
-- it covered by one lease must not lie in a site that another one covers. The lock of the business is the one the leases are
-- written under, so a lease saved at the same time is seen here or sees the floor where it now is. A draft is not asked: it is
-- checked when it is saved and when it becomes active.
create function public.lease_floors_check(p_workspace_id uuid, p_levels uuid[])
returns void language plpgsql security definer set search_path = '' as $fn$
declare l public.premises_leases;
begin
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  for l in
    select x.* from public.premises_leases x
     where x.workspace_id = p_workspace_id and x.status in ('active', 'notice_given')
       and exists (select 1 from public.lease_places p
                    cross join lateral public.lease_place_spot(p.workspace_id, p.kind, p.place_id) s
                    where p.lease_id = x.id and s.ids && p_levels)
     order by x.starts_on, x.id loop
    begin
      perform public.lease_places_check(l);
    exception when sqlstate 'DKG11' then
      if public.has_permission(p_workspace_id, 'viewFinances') or public.has_permission(p_workspace_id, 'manageLease') then raise; end if;
      -- the refusal names the other lease and its lessor, which this person does not read
      perform public.refuse('DKG11', '{"field": "site_id", "reason": "covered"}'::jsonb,
        'this floor cannot belong to that site while a lease runs; ask somebody who reads the leases');
    end;
  end loop;
end;
$fn$;
revoke execute on function public.lease_floors_check(uuid, uuid[]) from public, anon, authenticated;

-- A floor that was given another site, whoever wrote it: the page, the table itself, a plan that is merged in, or the end of
-- its site, which leaves it to the default one. And a site that becomes the default one: it takes in every floor without a site.
create function public.lease_floor_moved()
returns trigger language plpgsql security definer set search_path = '' as $fn$
begin
  perform public.lease_floors_check(new.workspace_id, case when tg_table_name = 'levels' then array[new.id]
    else array(select v.id from public.levels v where v.workspace_id = new.workspace_id and v.site_id is null) end);
  return null;
end;
$fn$;
revoke execute on function public.lease_floor_moved() from public, anon, authenticated;
create trigger lease_floor_moved after update on public.levels for each row
  when (old.site_id is distinct from new.site_id) execute function public.lease_floor_moved();
create trigger lease_default_site_moved after update on public.sites for each row
  when (new.is_default and not old.is_default) execute function public.lease_floor_moved();

-- Gives a floor its site, or none: then it belongs to the default one. The lock of the business comes before the floor, in the
-- order in which the leases take it. Its refusals keep their words and carry a code now.
-- restates 0168: with the patches of 0180, 0745 and 1403
create or replace function public.set_level_site(p_level_id uuid, p_site_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare v_ws uuid;
begin
  select workspace_id into v_ws from public.levels where id = p_level_id;
  if v_ws is null then perform public.refuse('DKN04', '{"reason": "level_unknown"}'::jsonb, 'unknown level'); end if;
  if not public.has_permission(v_ws, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  if p_site_id is not null then perform public.require_feature(v_ws, 'multiSite'); end if;
  perform pg_advisory_xact_lock(hashtext(v_ws::text));
  if p_site_id is not null and not exists (select 1 from public.sites where id = p_site_id and workspace_id = v_ws) then
    perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'site is not in this workspace');
  end if;
  update public.levels set site_id = p_site_id where id = p_level_id;
end;
$fn$;
revoke execute on function public.set_level_site(uuid, uuid) from public, anon;

-- Deletes a site other than the default one, which its floors and members go to. The lock of the business comes first, as above.
-- restates 0168: with the patches of 0180 and 0745
create or replace function public.delete_site(p_site_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare v_site public.sites;
begin
  select * into v_site from public.sites where id = p_site_id;
  if v_site.id is null then perform public.refuse('DKN04', '{"reason": "site_unknown"}'::jsonb, 'unknown site'); end if;
  if not public.has_permission(v_site.workspace_id, 'manageSites') then raise exception 'admins only' using errcode = 'DKN01'; end if;
  perform pg_advisory_xact_lock(hashtext(v_site.workspace_id::text));
  -- read under the lock: another site may have become the default one
  if (select s.is_default from public.sites s where s.id = p_site_id) then perform public.refuse('DKG11', '{"field": "site", "reason": "is_default"}'::jsonb, 'the default site cannot be deleted'); end if;
  update public.levels set site_id = null where site_id = p_site_id;
  update public.members set home_site_id = null where home_site_id = p_site_id;
  delete from public.sites where id = p_site_id;
end;
$fn$;
revoke execute on function public.delete_site(uuid) from public, anon;

select public.set_deskilo_schema_version(1445);
