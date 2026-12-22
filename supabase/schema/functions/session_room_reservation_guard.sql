-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_reservation_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_hit record;
begin
  if new.room_id is null or not public.session_state_occupies(new.state) then return new; end if;
  if tg_op = 'UPDATE' and old.room_id is not distinct from new.room_id and public.session_state_occupies(old.state)
     and old.occupied = new.occupied then
    return new;
  end if;
  -- shared: sessions exclude each other by their own constraint; only a reservation has to wait for them
  perform pg_advisory_xact_lock_shared(hashtextextended('session-room:' || new.room_id::text, 4353));
  if public.session_room_held(new.workspace_id, new.room_id, new.practitioner_id, new.occupied) then
    select x.starts_at, x.ends_at into v_hit
      from public.session_room_reservations x
     where x.workspace_id = new.workspace_id and x.room_id = new.room_id and x.state in ('requested', 'reserved')
       and tstzrange(x.starts_at, x.ends_at, '[)') && new.occupied
     order by x.starts_at
     limit 1;
    raise exception 'the room is reserved then' using errcode = 'DKO15', detail = 'room_reserved',
          hint = jsonb_build_object('starts_at', v_hit.starts_at, 'ends_at', v_hit.ends_at)::text;
  end if;
  return new;
end;
$function$
