-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.reservation_room_charge()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_open public.reservation_charges;
  v_counts boolean := new.status in ('reserved', 'checked_in', 'completed');
  v_desk uuid;
  v_office uuid;
  v_rental public.room_rentals;
  v_tz text;
  v_rules jsonb;
  v_bound int;
  v_half numeric;
  v_unit text;
  v_units int;
  v_fee bigint;
  v_vat numeric;
  v_name text;
  v_day date;
  v_period text;
  v_desc text;
  v_charge uuid;
  v_want boolean := false;
  v_quote jsonb;
  v_line uuid;
begin
  select * into v_open from public.reservation_charges c
   where c.reservation_id = new.id and c.reversed_at is null;
  if not v_counts and v_open.id is null then return new; end if;
  -- A booking that still counts and has not changed shape keeps its charge:
  -- checking in, completing, or the rental ending afterwards unwind nothing.
  if tg_op = 'UPDATE' and v_counts and v_open.id is not null
     and (old.starts_at, old.ends_at, old.member_id, old.seat_id, old.desk_id, old.office_id, old.level_id)
         is not distinct from
         (new.starts_at, new.ends_at, new.member_id, new.seat_id, new.desk_id, new.office_id, new.level_id) then
    return new;
  end if;
  if v_counts and v_open.id is not null then
    -- under the lock of the charge: an invoice being issued is waited for, and seen
    -- the lock of a bill before the lock of the charge, in the order a bill takes them
    perform pg_advisory_xact_lock(hashtext(new.workspace_id::text));
    select * into v_open from public.reservation_charges c where c.id = v_open.id for update;
    if v_open.invoice_id is not null then
      perform public.rental_charge_invoiced_refuse(v_open, v_open.invoice_id);
    end if;
  end if;

  if v_counts then
    v_desk := coalesce(new.desk_id, (select s.desk_id from public.seats s where s.id = new.seat_id));
    v_office := coalesce(new.office_id, (select d.office_id from public.desks d where d.id = v_desk));
    if new.rented then
      -- #4690, #4720 a place of the business rented out: priced by its rate card, in the unit the rental chose
      v_quote := public.price_rule_quote(new.workspace_id,
                   case when new.seat_id is not null then 'seat' when new.desk_id is not null then 'desk'
                        when new.office_id is not null then 'office' else 'level' end,
                   coalesce(new.seat_id, new.desk_id, new.office_id, new.level_id), new.starts_at, new.ends_at,
                   new.rental_unit);
      v_want := v_quote is not null;
    else
      select * into v_rental from public.room_rentals r
       where r.office_id = v_office and r.status = 'active' and new.level_id is null;
      v_want := v_rental.id is not null;
    end if;
  end if;
  if not v_want and v_open.id is null then return new; end if;

  select w.timezone, w.booking_rules into v_tz, v_rules from public.workspaces w where w.id = new.workspace_id;
  v_bound := coalesce((v_rules->>'half_boundary_minutes')::int, 720);
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  v_half := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;

  if v_want and new.rented then
    -- a flat line is one whole; amount = units × the unit's fee either way
    v_unit := v_quote ->> 'unit';
    v_line := (v_quote ->> 'line_id')::uuid;
    v_units := case when v_quote ->> 'mode' = 'flat' then 1 else (v_quote ->> 'units')::int end;
    v_fee := case when v_quote ->> 'mode' = 'flat' then (v_quote ->> 'amount_minor')::bigint
                  else (v_quote ->> 'unit_price_minor')::bigint end;
  elsif v_want then
    select q.unit, q.n, q.fee_cents into v_unit, v_units, v_fee
      from (select f.unit, f.fee_cents,
                   public.room_use_units(f.unit, new.starts_at, new.ends_at, v_tz, v_bound,
                                         v_rules->>'granularity', v_half) as n
              from (select r.unit, r.fee_cents from public.room_fees_for(v_rental.id, new.member_id) r) f
             where f.fee_cents > 0) q
     order by q.n * q.fee_cents, q.unit
     limit 1;
    v_want := v_unit is not null;
  end if;

  -- The price the member accepted stays while the billable shape is the same.
  if v_want and v_open.id is not null
     and v_open.rental_id is not distinct from v_rental.id
     and v_open.member_id = new.member_id
     and v_open.unit = v_unit and v_open.units = v_units
     and v_open.price_line_id is not distinct from v_line then
    return new;
  end if;

  if v_open.id is not null then
    perform public.reservation_charge_reverse(v_open.id);
  end if;
  if not v_want then return new; end if;

  v_day := (new.starts_at at time zone v_tz)::date;
  v_period := to_char(v_day, 'YYYY-MM');
  if not new.rented then
    perform pg_advisory_xact_lock(hashtext(new.workspace_id::text));
    v_period := public.member_open_charge_period(new.member_id, v_period);
  end if;
  if new.rented and new.seat_id is not null then
    select s.name into v_name from public.seats s where s.id = new.seat_id;
  end if;
  if v_name is null then
    select o.name into v_name from public.offices o where o.id = v_office;
  end if;
  if v_name is null and new.level_id is not null then
    select l.name into v_name from public.levels l where l.id = new.level_id;
  end if;
  v_desc := coalesce(v_name, '') || ' · ' || to_char(v_day, 'YYYY-MM-DD');
  if public.workspace_charges_vat(new.workspace_id) then
    v_vat := coalesce(public.workspace_default_vat_percent(new.workspace_id, v_day), 0);
  else
    v_vat := 0;
  end if;

  insert into public.ledger_entries
    (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, vat_percent,
     text_facts)
  values (new.workspace_id, new.member_id, 'charge', 'service', (v_units * v_fee)::int,
          v_desc, v_period, v_day, v_vat,
          -- #3809: the room and the day as they were; the document prints them
          -- in its own language, the description stays the fallback.
          jsonb_build_object('kind', 'room_day', 'version', 1,
            'values', jsonb_build_object('room', coalesce(v_name, ''), 'day', v_day::text)))
  returning id into v_charge;
  insert into public.reservation_charges
    (workspace_id, reservation_id, member_id, rental_id, rental_revision, unit, units,
     unit_fee_cents, amount_cents, vat_percent, period, description, ledger_charge_id, price_line_id)
  values (new.workspace_id, new.id, new.member_id, v_rental.id, coalesce(v_rental.revision, 0), v_unit, v_units,
          v_fee, (v_units * v_fee)::int, v_vat, v_period, v_desc, v_charge, v_line);
  return new;
end;
$function$
