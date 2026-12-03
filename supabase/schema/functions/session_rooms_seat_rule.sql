-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_rooms_seat_rule()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO 'public'
AS $function$
begin
  if new.seat_id is not null
     and not exists (select 1 from public.seats s where s.id = new.seat_id and s.workspace_id = new.workspace_id) then
    raise exception 'a room links a seat of its own business' using errcode = 'DKO01', detail = 'seat_unknown';
  end if;
  return new;
end;
$function$
