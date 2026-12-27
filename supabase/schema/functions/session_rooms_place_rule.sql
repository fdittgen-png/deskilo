-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_rooms_place_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ours boolean;
  v_resource text;
begin
  if new.place_id is null then return new; end if;
  if new.place_kind = 'seat' then
    select s.resource_kind into v_resource from public.seats s where s.id = new.place_id and s.workspace_id = new.workspace_id;
    if v_resource <> 'room' then
      -- the seat of these words is one to sit on; the app says it in the reader's language by the detail
      raise exception 'a class room is an office, a table or a level, never a seat' using errcode = 'DKO01', detail = 'place_seat';
    end if;
    v_ours := v_resource is not null;
  else
    -- now: only whether the place is one of the business
    v_ours := exists (select 1 from public.place_path(new.workspace_id, new.place_kind, new.place_id, null) p where p.id = new.place_id);
  end if;
  if not v_ours then
    raise exception 'a room is a place of its own business' using errcode = 'DKO01', detail = 'place_unknown';
  end if;
  -- the bookings that meet the room's classes are listed by session_room_place_clashes_v1, never refused here
  return new;
end;
$function$
