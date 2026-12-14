-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one trigger function and its trigger on session_timetable_entries; no row changes)
--
-- #4804 item 4 -- a timetable entry's places were never compared with its room's: a room of 10 took an entry of 30, and
-- a one-person cabin a class of 12. From here an entry is refused (DKO01 room_too_small, the room's capacity in the
-- hint) when it is written with more places than its room holds. The check runs when the entry is created or when its
-- places or its room change, so an entry written before this file keeps being edited in its other fields; an online
-- entry has no room and no limit beside the timetable's own (1074).

create or replace function public.session_entry_room_capacity()
returns trigger
language plpgsql
set search_path to ''
as $fn$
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
$fn$;

revoke execute on function public.session_entry_room_capacity() from public, anon, authenticated;

drop trigger if exists session_entry_room_capacity on public.session_timetable_entries;
create trigger session_entry_room_capacity before insert or update on public.session_timetable_entries
  for each row execute function public.session_entry_room_capacity();

select public.set_deskilo_schema_version(1179);
