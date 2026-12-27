-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.lease_places_standing(p_workspace_id uuid, p_kinds text[], p_ids uuid[], p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(place_id uuid, inner_ids uuid[], what text, what_id uuid, item jsonb, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO ''
AS $function$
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
$function$
