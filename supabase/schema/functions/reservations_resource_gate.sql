-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservations_resource_gate()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_kind text;
  v_parking text;
begin
  if new.seat_id is null then return new; end if;
  select s.resource_kind, s.parking_kind into v_kind, v_parking
    from public.seats s where s.id = new.seat_id;
  if v_kind is not null and v_kind <> 'seat'
     and not public.resource_kind_enabled(new.workspace_id, v_kind) then
    raise exception 'the % feature is off', public.resource_kind_feature(v_kind)
      using errcode = '42501';
  end if;
  if v_parking = 'ev' and not exists (
       select 1 from public.charging_stations c
        where c.seat_id = new.seat_id and c.active) then
    raise exception 'the charging station of this slot is not available';
  end if;
  return new;
end;
$function$
