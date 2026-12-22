-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_room_lock(p_workspace_id uuid, p_room_ids uuid[])
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  c record;
begin
  for c in
    select distinct h.depth, h.id
      from public.session_rooms r
      cross join lateral public.place_chain(r.place_kind, r.place_id) h
     where r.workspace_id = p_workspace_id and r.id = any (p_room_ids) and r.place_id is not null
     order by h.depth, h.id
  loop
    -- the lock session_shared_room_guard and reservation_shared_room_guard take
    perform pg_advisory_xact_lock(hashtextextended('room-place:' || c.id, 4690));
  end loop;
  for c in select distinct i as id from unnest(p_room_ids) i where i is not null order by i loop
    perform pg_advisory_xact_lock(hashtextextended('session-room:' || c.id, 4353));
  end loop;
end;
$function$
