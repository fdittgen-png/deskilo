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
begin
  if new.place_id is null then return new; end if;
  if new.place_kind = 'seat' then
    raise exception 'a class room is an office, a table or a level, never a seat' using errcode = 'DKO01',
          detail = 'place_seat';
  end if;
  -- (a CASE inside an IF condition would end the condition at its first THEN)
  v_ours := case new.place_kind
              when 'desk' then exists (select 1 from public.desks d where d.id = new.place_id and d.workspace_id = new.workspace_id)
              when 'office' then exists (select 1 from public.offices o where o.id = new.place_id and o.workspace_id = new.workspace_id)
              when 'level' then exists (select 1 from public.levels l where l.id = new.place_id and l.workspace_id = new.workspace_id)
            end;
  if not coalesce(v_ours, false) then
    raise exception 'a room is a place of its own business' using errcode = 'DKO01', detail = 'place_unknown';
  end if;
  -- #4719 the bookings that meet the room's classes are listed by session_room_place_clashes_v1, never refused here
  return new;
end;
$function$
