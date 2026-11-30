-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.seat_accessories_same_workspace()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_seat_ws uuid;
  v_accessory_ws uuid;
begin
  select workspace_id into v_seat_ws
    from public.seats where id = new.seat_id;
  select workspace_id into v_accessory_ws
    from public.accessories where id = new.accessory_id;
  if v_seat_ws is null or v_accessory_ws is null
     or v_seat_ws <> v_accessory_ws then
    raise exception 'seat and accessory must belong to the same workspace';
  end if;
  new.workspace_id := v_seat_ws;
  return new;
end;
$function$
