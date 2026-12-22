-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_takers(p_workspace_id uuid, p_room_id uuid, p_span tstzrange, p_except uuid DEFAULT NULL::uuid, p_practitioner_id uuid DEFAULT NULL::uuid, p_time tstzrange DEFAULT NULL::tstzrange)
 RETURNS TABLE(kind text, starts_at timestamp with time zone, ends_at timestamp with time zone)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select case when sv.offered_as = 'appointment' then 'appointment' else 'class' end, lower(s.occupied), upper(s.occupied)
    from public.sessions s
    left join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
   where s.workspace_id = p_workspace_id and s.room_id = p_room_id and s.id is distinct from p_except
     and public.session_state_occupies(s.state) and s.occupied && p_span
  union all
  select 'reservation', lower(x.occupied), upper(x.occupied)
    from public.session_room_reservations x
   where x.workspace_id = p_workspace_id and x.room_id = p_room_id and x.id is distinct from p_except
     and x.state in ('requested', 'reserved') and x.occupied && p_span
     -- one that still waits for its approval admits nothing yet
     and not (x.purpose = 'business' and x.state = 'reserved' and x.practitioner_id is not distinct from p_practitioner_id
              and tstzrange(x.starts_at, x.ends_at, '[)') @> coalesce(p_time, p_span))
  union all
  select 'booking', b.starts_at, b.ends_at
    from public.session_rooms r
    join public.reservations b on b.workspace_id = r.workspace_id
   where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
     and b.status in ('reserved', 'checked_in') and tstzrange(b.starts_at, b.ends_at) && p_span
     and public.places_meet(case when b.seat_id is not null then 'seat' when b.desk_id is not null then 'desk'
                                 when b.office_id is not null then 'office' else 'level' end,
                            coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id), r.place_kind, r.place_id)
$function$
