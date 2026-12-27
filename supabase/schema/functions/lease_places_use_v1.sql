-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_use_v1(p_workspace_id uuid, p_lease_id uuid, p_on date DEFAULT NULL::date)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
