-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_shared_room_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_place uuid;
  c record;
  v_hit record;
begin
  if new.room_id is null or not public.session_state_occupies(new.state) then return new; end if;
  select r.place_kind, r.place_id into v_kind, v_place from public.session_rooms r where r.id = new.room_id;
  if v_place is null then return new; end if;
  for c in select * from public.place_chain(v_kind, v_place) order by depth loop
    perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  select r.starts_at, r.ends_at into v_hit
    from public.reservations r
   where r.workspace_id = new.workspace_id and r.status in ('reserved', 'checked_in')
     and tstzrange(r.starts_at, r.ends_at) && new.occupied
     and public.places_meet(case when r.seat_id is not null then 'seat' when r.desk_id is not null then 'desk'
                                 when r.office_id is not null then 'office' else 'level' end,
                            coalesce(r.seat_id, r.desk_id, r.office_id, r.level_id), v_kind, v_place)
   order by r.starts_at
   limit 1;
  if found then
    raise exception 'the room''s place is booked then' using errcode = 'DKO15', detail = 'room_place_booked',
          hint = jsonb_build_object('starts_at', v_hit.starts_at, 'ends_at', v_hit.ends_at)::text;
  end if;
  return new;
end;
$function$
