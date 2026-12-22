-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_hit(p_workspace_id uuid, p_room_id uuid, p_span tstzrange)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('by', h.by, 'starts_at', h.a, 'ends_at', h.z,
                            'from', to_char(h.a at time zone w.timezone, 'HH24:MI'),
                            'until', to_char(h.z at time zone w.timezone, 'HH24:MI'))
    from (
      select case when sv.offered_as = 'appointment' then 'appointment' else 'class' end as by,
             lower(s.occupied) as a, upper(s.occupied) as z
        from public.sessions s
        join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
       where s.workspace_id = p_workspace_id and s.room_id = p_room_id and public.session_state_occupies(s.state)
         and s.occupied && p_span
      union all
      select 'reservation', x.starts_at, x.ends_at
        from public.session_room_reservations x
       where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.state in ('requested', 'reserved')
         and tstzrange(x.starts_at, x.ends_at, '[)') && p_span
      union all
      select 'booking', b.starts_at, b.ends_at
        from public.session_rooms r
        join public.reservations b on b.workspace_id = r.workspace_id and b.status in ('reserved', 'checked_in')
         and tstzrange(b.starts_at, b.ends_at) && p_span
       where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
         and public.places_meet(case when b.seat_id is not null then 'seat' when b.desk_id is not null then 'desk'
                                     when b.office_id is not null then 'office' else 'level' end,
                                coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id), r.place_kind, r.place_id)) h
    join public.workspaces w on w.id = p_workspace_id
   order by h.a, h.by
   limit 1
$function$
