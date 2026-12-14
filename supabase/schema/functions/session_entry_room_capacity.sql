-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_entry_room_capacity()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare
  v_room_capacity int;
begin
  if new.room_id is null
     or (tg_op = 'UPDATE' and new.capacity is not distinct from old.capacity and new.room_id is not distinct from old.room_id) then
    return new;
  end if;
  select r.capacity into v_room_capacity from public.session_rooms r where r.id = new.room_id and r.workspace_id = new.workspace_id;
  if v_room_capacity is not null and new.capacity > v_room_capacity then
    raise exception 'the room holds fewer people than the entry''s places' using errcode = 'DKO01', detail = 'room_too_small',
          hint = v_room_capacity::text;
  end if;
  return new;
end;
$function$
