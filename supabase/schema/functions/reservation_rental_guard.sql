-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_rental_guard()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_desk uuid;
  v_office uuid;
  v_level uuid;
  v_kind text;
  v_rental public.room_rentals;
  v_tz text;
  v_first date;
  v_last date;
  v_booked boolean;
begin
  if new.status not in ('reserved', 'checked_in') then return new; end if;

  v_desk := coalesce(new.desk_id, (select s.desk_id from public.seats s where s.id = new.seat_id));
  v_office := coalesce(new.office_id, (select d.office_id from public.desks d where d.id = v_desk));
  v_level := coalesce(new.level_id, (select o.level_id from public.offices o where o.id = v_office));
  select l.kind into v_kind from public.levels l where l.id = v_level;
  if v_kind is null or v_kind = 'own' then
    -- an own level may still hold a rental row (never created, but be exact)
    if v_office is null or not exists (select 1 from public.room_rentals r where r.office_id = v_office) then
      return new;
    end if;
  end if;

  if new.level_id is not null then
    raise exception 'a rented room is booked room by room, not as a whole level'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'whole_level')::text;
  end if;
  select * into v_rental from public.room_rentals r where r.office_id = v_office;
  if v_rental.id is null or v_rental.status <> 'active' then
    raise exception 'that room is not rented'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_leased')::text;
  end if;

  select w.timezone into v_tz from public.workspaces w where w.id = new.workspace_id;
  v_first := (new.starts_at at time zone v_tz)::date;
  v_last := ((new.ends_at - make_interval(secs => 1)) at time zone v_tz)::date;
  if v_first < v_rental.available_from then
    raise exception 'that room is available from %', to_char(v_rental.available_from, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'not_yet_available', 'date', v_rental.available_from)::text;
  end if;
  if v_rental.available_until is not null and v_last > v_rental.available_until then
    raise exception 'that room is available until %', to_char(v_rental.available_until, 'YYYY-MM-DD')
      using errcode = 'DKK48',
            detail = jsonb_build_object('reason', 'no_longer_available', 'date', v_rental.available_until)::text;
  end if;
  -- a rental that is booked already: the same customer, place and times, only its status changes (the customer is checked in)
  v_booked := tg_op = 'UPDATE' and old.rented and old.status in ('reserved', 'checked_in')
    and (old.member_id, old.seat_id, old.desk_id, old.office_id, old.level_id, old.starts_at, old.ends_at)
        is not distinct from
        (new.member_id, new.seat_id, new.desk_id, new.office_id, new.level_id, new.starts_at, new.ends_at);
  -- the switch counts for a rental to a billing customer alone; it is asked here and not in room_audience_has, which also
  -- decides who sees the room
  if not public.room_audience_has(v_rental.id, new.member_id)
     and not (new.rented and (v_rental.open_to_customers or v_booked)
              and exists (select 1 from public.members m where m.id = new.member_id
                            and (m.status = 'customer' or public.former_member_is_customer(m) or (v_booked and public.customer_record_kept(m))))) then
    raise exception 'that room is not open to you'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_open_to_customer')::text;
  end if;
  return new;
end;
$function$
