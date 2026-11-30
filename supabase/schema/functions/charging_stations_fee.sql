-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.charging_stations_fee()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
begin
  if tg_op in ('UPDATE', 'DELETE') and old.accessory_id is not null
     and (tg_op = 'DELETE' or new.accessory_id is distinct from old.accessory_id) then
    delete from public.seat_accessories
     where seat_id = old.seat_id and accessory_id = old.accessory_id;
  end if;
  if tg_op in ('INSERT', 'UPDATE') and new.accessory_id is not null then
    insert into public.seat_accessories (workspace_id, seat_id, accessory_id)
    values (new.workspace_id, new.seat_id, new.accessory_id)
    on conflict do nothing;
  end if;
  return null;
end;
$function$
