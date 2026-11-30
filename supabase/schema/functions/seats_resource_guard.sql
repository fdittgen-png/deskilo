-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.seats_resource_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_area text;
begin
  if tg_op = 'UPDATE' and new.resource_kind is distinct from old.resource_kind then
    raise exception 'the kind of a resource cannot change';
  end if;
  if new.resource_kind <> 'seat' then
    if tg_op = 'INSERT' and not public.resource_kind_enabled(new.workspace_id, new.resource_kind) then
      raise exception 'the % feature is off', public.resource_kind_feature(new.resource_kind)
        using errcode = '42501';
    end if;
    if new.resource_kind = 'room' and new.slot_minutes is null then
      new.slot_minutes := 60;
    elsif new.resource_kind = 'parking' and new.slot_minutes is null then
      new.slot_minutes := 1440;
    end if;
  end if;
  if tg_op = 'INSERT' or new.desk_id is distinct from old.desk_id then
    select o.area_kind into v_area from public.desks d
      join public.offices o on o.id = d.office_id where d.id = new.desk_id;
    if v_area is not null and (new.resource_kind = 'parking') <> (v_area = 'parking') then
      raise exception 'a parking slot sits in a parking area, and only there';
    end if;
  end if;
  if tg_op = 'UPDATE' and new.parking_kind is distinct from old.parking_kind
     and new.parking_kind is distinct from 'ev'
     and exists (select 1 from public.charging_stations c where c.seat_id = new.id) then
    raise exception 'a slot with a charging station stays an EV slot';
  end if;
  return new;
end;
$function$
