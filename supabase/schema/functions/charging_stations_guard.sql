-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charging_stations_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_kind text;
  v_parking text;
begin
  select s.workspace_id, s.resource_kind, s.parking_kind into v_ws, v_kind, v_parking
    from public.seats s where s.id = new.seat_id;
  if v_ws is null then raise exception 'unknown slot'; end if;
  if v_kind <> 'parking' or v_parking <> 'ev' then
    raise exception 'a charging station belongs to an EV parking slot';
  end if;
  new.workspace_id := v_ws;
  if tg_op = 'INSERT' and not public.resource_kind_enabled(v_ws, 'parking') then
    raise exception 'the parking feature is off' using errcode = '42501';
  end if;
  if tg_op = 'UPDATE' and new.seat_id is distinct from old.seat_id then
    raise exception 'a charging station stays on its slot';
  end if;
  if new.accessory_id is not null and not exists (
       select 1 from public.accessories a
        where a.id = new.accessory_id and a.workspace_id = v_ws) then
    raise exception 'the fee accessory belongs to another workspace';
  end if;
  return new;
end;
$function$
