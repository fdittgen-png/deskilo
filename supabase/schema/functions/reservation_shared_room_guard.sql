-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_shared_room_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_node uuid;
  c record;
  v_hit record;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;
  v_kind := case when new.seat_id is not null then 'seat' when new.desk_id is not null then 'desk'
                 when new.office_id is not null then 'office' when new.level_id is not null then 'level' end;
  v_node := coalesce(new.seat_id, new.desk_id, new.office_id, new.level_id);
  if v_node is null then return new; end if;
  for c in select * from public.place_chain(v_kind, v_node) order by depth loop
    perform pg_advisory_xact_lock_shared(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select s.starts_at, coalesce(sv.name, '') as name into v_hit
    from public.sessions s
    join public.session_rooms rm on rm.id = s.room_id
    left join public.services sv on sv.id = s.service_id
   where s.workspace_id = new.workspace_id and public.session_state_occupies(s.state) and rm.place_id is not null
     and s.occupied && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by s.starts_at
   limit 1;
  if found then
    raise exception 'the place holds a class then' using errcode = 'DKK37', detail = 'place_holds_class',
          hint = jsonb_build_object('class', v_hit.name, 'starts_at', v_hit.starts_at)::text;
  end if;
  -- a practitioner's reservation, or a blocked room, holds the place as a class does
  select x.starts_at into v_hit
    from public.session_room_reservations x
    join public.session_rooms rm on rm.workspace_id = x.workspace_id and rm.id = x.room_id
   where x.workspace_id = new.workspace_id and x.state in ('requested', 'reserved') and rm.place_id is not null
     and tstzrange(x.starts_at, x.ends_at, '[)') && tstzrange(new.starts_at, new.ends_at)
     and public.places_meet(v_kind, v_node, rm.place_kind, rm.place_id)
   order by x.starts_at
   limit 1;
  if found then
    raise exception 'the room on this place is reserved then' using errcode = 'DKK37', detail = 'place_room_reserved',
          hint = jsonb_build_object('class', '', 'starts_at', v_hit.starts_at)::text;
  end if;
  return new;
end;
$function$
