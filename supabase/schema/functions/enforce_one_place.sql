-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.enforce_one_place()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_allowance int;
  v_overlaps int;
begin
  if new.status in ('reserved', 'checked_in') and not new.rented
       and not public.seat_is_resource(new.seat_id) then
    v_allowance := public.member_simultaneous_allowance(new.member_id);
    select count(*) into v_overlaps from public.reservations r
      where r.member_id = new.member_id
        and r.id <> new.id and not r.rented
        and not public.seat_is_resource(r.seat_id)
        and r.status in ('reserved', 'checked_in')
        and tstzrange(r.starts_at, r.ends_at)
            && tstzrange(new.starts_at, new.ends_at);
    if v_overlaps >= v_allowance then
      -- the client pins the leading substring; the count is context
      raise exception 'you already have a reservation in that period (at most % at a time)',
        v_allowance using errcode = 'DKK19';
    end if;
  end if;
  return new;
end;
$function$
