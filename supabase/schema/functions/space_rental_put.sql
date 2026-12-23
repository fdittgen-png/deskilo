-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.space_rental_put(p_workspace_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_unit text)
 RETURNS reservation_charges
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_id uuid;
  v_charge public.reservation_charges;
begin
  insert into public.reservations (workspace_id, member_id, level_id, office_id, desk_id, seat_id, starts_at, ends_at,
                                   status, rented, rental_unit)
  values (p_workspace_id, p_customer_id, case when p_kind = 'level' then p_place_id end,
          case when p_kind = 'office' then p_place_id end, case when p_kind = 'desk' then p_place_id end,
          case when p_kind = 'seat' then p_place_id end, p_starts_at, p_ends_at, 'reserved', true, p_unit)
  returning id into v_id;
  select * into v_charge from public.reservation_charges c where c.reservation_id = v_id and c.reversed_at is null;
  if v_charge.id is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return v_charge;
end $function$
