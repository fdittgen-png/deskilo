-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- The price of a place is found by every person who may ask for it, and a room of a rented floor is refused with a code:
--   * room_use_units and refuse are callable by a signed-in person, as the functions that need them already are.
--   * reservation_rental_guard refuses with DKK48 and names which of its five rules refused; its words are unchanged.
--   * mcp_execute_v1, mcp_read_v1 and create_sample_data list DKK48 beside the other booking refusals: until now they knew
--     these refusals by the general state.

-- Both work from their arguments alone and read no row: room_use_units counts the units of a length, refuse only raises.
-- price_rule_quote, price_unit_span_end and currency_minor_digits run with the rights of the person who asks and call them.
grant execute on function public.room_use_units(text, timestamptz, timestamptz, text, int, text, numeric) to authenticated;
grant execute on function public.refuse(text, jsonb, text) to authenticated;

comment on function public.room_use_units(text, timestamptz, timestamptz, text, int, text, numeric) is
  'How many hours, half days or days a length covers in the time zone of the business. Reads no table.';
comment on function public.refuse(text, jsonb, text) is
  'Raises a refusal with its DK code, its details and its words. Reads and writes nothing.';

-- Refuses a booking of a rented room that its lease does not allow. The detail of DKK48 is {"reason", "date"}: whole_level,
-- not_leased, not_yet_available (date: the first day), no_longer_available (date: the last day), not_open_to_customer.
-- restates 0496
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
  v_last := ((new.ends_at - interval '1 second') at time zone v_tz)::date;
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
  if not public.room_audience_has(v_rental.id, new.member_id) then
    raise exception 'that room is not open to you'
      using errcode = 'DKK48', detail = jsonb_build_object('reason', 'not_open_to_customer')::text;
  end if;
  return new;
end;
$function$;
revoke execute on function public.reservation_rental_guard() from public, anon, authenticated;

-- Replaces a text that stands exactly once in a function; null when it does not.
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- The three functions that answer or skip a booking refusal list its code. They caught this one by the general state, so
-- without the code an assistant would read a fault, and the sample data would stop at a room nobody may book.
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.mcp_execute_v1(uuid, uuid, text, jsonb, uuid)'::regprocedure),
             $o$or sqlstate 'DKK41'$o$, $n$or sqlstate 'DKK41' or sqlstate 'DKK48'$n$);
  if v_def is null then raise exception 'mcp_execute_v1: its anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.mcp_read_v1(uuid, public.members, text, jsonb)'::regprocedure),
             $o$or sqlstate 'DKK36'$o$, $n$or sqlstate 'DKK36' or sqlstate 'DKK48'$n$);
  if v_def is null then raise exception 'mcp_read_v1: its anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.create_sample_data(uuid, uuid)'::regprocedure),
             $o$or sqlstate 'DKK36'$o$, $n$or sqlstate 'DKK36' or sqlstate 'DKK48'$n$);
  if v_def is null then raise exception 'create_sample_data: its anchor is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1303);
