-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- #4720 R1 -- a place's rental rate card, on the shared price rule of #4718 (1116: price_unit_known).
--   * How many units a span holds, and where a length of n units ends, are defined once: price_units_in and
--     price_unit_span_end, in the business's time zone and by its booking rules. The app's mirror
--     (lib/features/money/domain/price_units.dart) is pinned to the case rows of pgTAP 720.

-- ── how many units a span holds ────────────────────────────────────────────────────────────────────────
-- hour, half_day and day are counted by room_use_units (the leases' count), so the two never drift apart.
-- week: the local days touched ÷ 7, rounded up (a rental runs every calendar day). month: the fewest calendar months
-- from the start's local time that reach the end (a start on the 31st falls on the month's last day). year: the months
-- ÷ 12, rounded up. flat and session: 1. An empty span holds 0; an unknown unit, or a span longer than ten years (3660
-- days), has no count (null): no price is quoted for it.
create or replace function public.price_units_in(p_unit text, p_from timestamptz, p_to timestamptz, p_tz text,
                                                 p_rules jsonb)
returns integer
language plpgsql
stable
set search_path = public
as $fn$
declare
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_half numeric := greatest(1, coalesce((p_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_s timestamp;
  v_e timestamp;
  v_m int;
begin
  if not public.price_unit_known(p_unit) or p_from is null or p_to is null then return null; end if;
  if p_to <= p_from then return 0; end if;
  if p_to - p_from > interval '3660 days' then return null; end if;
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  if p_unit in ('hour', 'half_day', 'day') then
    return public.room_use_units(p_unit, p_from, p_to, p_tz, v_bound, p_rules->>'granularity', v_half);
  elsif p_unit = 'week' then
    return ceil(public.room_use_units('day', p_from, p_to, p_tz, v_bound, null, v_half) / 7.0)::int;
  elsif p_unit in ('month', 'year') then
    v_s := p_from at time zone p_tz;
    v_e := p_to at time zone p_tz;
    v_m := (extract(year from v_e)::int - extract(year from v_s)::int) * 12
           + extract(month from v_e)::int - extract(month from v_s)::int;
    if v_s + make_interval(months => v_m) < v_e then v_m := v_m + 1; end if;
    v_m := greatest(1, v_m);
    return case p_unit when 'month' then v_m else ceil(v_m / 12.0)::int end;
  end if;
  return 1; -- flat, session
end;
$fn$;
revoke execute on function public.price_units_in(text, timestamptz, timestamptz, text, jsonb) from public, anon;
grant execute on function public.price_units_in(text, timestamptz, timestamptz, text, jsonb) to authenticated;

-- the same, by the business's own zone and rules
create or replace function public.price_units_in(p_unit text, p_from timestamptz, p_to timestamptz, p_workspace_id uuid)
returns integer
language sql
stable
set search_path = public
as $fn$
  select public.price_units_in(p_unit, p_from, p_to, w.timezone, coalesce(w.booking_rules, '{}'::jsonb))
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.price_units_in(text, timestamptz, timestamptz, uuid) from public, anon;
grant execute on function public.price_units_in(text, timestamptz, timestamptz, uuid) to authenticated;

-- ── where a length of n units ends ─────────────────────────────────────────────────────────────────────
-- price_units_in(unit, from, price_unit_span_end(unit, from, n)) = n for every unit and n ≥ 1.
-- hour: +n hours. day and week: the local midnight n (7n) days after the start's local date. month and year: +n (12n)
-- calendar months of local time. half_day: the first end, among the slot boundaries (and with the hours granularity the
-- half-day lengths), at which the span holds n, searched from the first day that can hold it. flat and session have no
-- length (null), and neither has a length above 1000 units, or above 120 half days (a longer rental is chosen in days,
-- weeks or months).
create or replace function public.price_unit_span_end(p_unit text, p_from timestamptz, p_n integer, p_tz text,
                                                       p_rules jsonb)
returns timestamptz
language plpgsql
stable
set search_path = public
as $fn$
declare
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_half numeric := greatest(1, coalesce((p_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_s timestamp := p_from at time zone p_tz;
  v_end timestamptz;
begin
  if not public.price_unit_known(p_unit) or p_from is null or p_n is null or p_n < 1 or p_n > 1000
     or p_unit in ('flat', 'session') or (p_unit = 'half_day' and p_n > 120) then
    return null;
  end if;
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  if p_unit = 'hour' then return p_from + make_interval(hours => p_n); end if;
  if p_unit = 'day' then return (v_s::date + p_n)::timestamp at time zone p_tz; end if;
  if p_unit = 'week' then return (v_s::date + 7 * p_n)::timestamp at time zone p_tz; end if;
  if p_unit = 'month' then return (v_s + make_interval(months => p_n)) at time zone p_tz; end if;
  if p_unit = 'year' then return (v_s + make_interval(months => 12 * p_n)) at time zone p_tz; end if;
  -- half_day: the count only grows at a candidate end, so the first candidate holding n is the end
  select c.t into v_end
    from (select (d.d0 + make_interval(mins => m.m)) at time zone p_tz as t
            -- a day holds at most two half days: the end falls no earlier than (n - 1) / 2 days after the start's
            from generate_series((v_s::date + greatest(0, (p_n - 1) / 2 - 1))::timestamp, (v_s::date + p_n + 1)::timestamp,
                                 interval '1 day') g
            cross join lateral (select g as d0) d
            cross join lateral (
              select 1440 as m
              union all select v_bound where coalesce(p_rules->>'granularity', '') <> 'hours'
              -- the hours granularity counts each local day's minutes in half-day lengths: from the start on its own
              -- day, from midnight after it
              union all select (case when d.d0 = v_s::date::timestamp then extract(epoch from (v_s - d.d0)) / 60 else 0 end
                                + j * v_half)::int
                          from generate_series(1, 2) j where p_rules->>'granularity' = 'hours') m
           where m.m between 1 and 1440) c
   where c.t > p_from and public.price_units_in('half_day', p_from, c.t, p_tz, p_rules) >= p_n
   order by c.t
   limit 1;
  return v_end;
end;
$fn$;
revoke execute on function public.price_unit_span_end(text, timestamptz, integer, text, jsonb) from public, anon;
grant execute on function public.price_unit_span_end(text, timestamptz, integer, text, jsonb) to authenticated;

create or replace function public.price_unit_span_end(p_unit text, p_from timestamptz, p_n integer, p_workspace_id uuid)
returns timestamptz
language sql
stable
set search_path = public
as $fn$
  select public.price_unit_span_end(p_unit, p_from, p_n, w.timezone, coalesce(w.booking_rules, '{}'::jsonb))
    from public.workspaces w where w.id = p_workspace_id
$fn$;
revoke execute on function public.price_unit_span_end(text, timestamptz, integer, uuid) from public, anon;
grant execute on function public.price_unit_span_end(text, timestamptz, integer, uuid) to authenticated;

-- ── a price rule's lines: unit × band → price, on exactly one owner ───────────────────────────────────
-- The owner is a catalogue entry (#4718) or a place of the business: a level, an office, a table or a seat. A line
-- charges `units × price_minor` (per_unit) or `price_minor` (flat) to a count of its unit that falls in its band
-- [from_units, to_units] (to_units null: open-ended). The bands of one owner and one unit never overlap (DKK42).
create table public.price_rule_lines (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  product_id uuid,
  level_id uuid references public.levels(id) on delete cascade,
  office_id uuid references public.offices(id) on delete cascade,
  desk_id uuid references public.desks(id) on delete cascade,
  seat_id uuid references public.seats(id) on delete cascade,
  unit text not null check (public.price_unit_known(unit)),
  from_units int not null default 1 check (from_units >= 1),
  to_units int check (to_units is null or to_units >= from_units),
  mode text not null default 'per_unit' check (mode in ('per_unit', 'flat')),
  price_minor bigint not null check (price_minor > 0),
  currency text not null check (currency ~ '^[A-Z]{3}$'),
  active boolean not null default true,
  revision int not null default 1 check (revision >= 1),
  check (num_nonnulls(product_id, level_id, office_id, desk_id, seat_id) = 1),
  foreign key (workspace_id, product_id) references public.session_entitlement_products (workspace_id, id) on delete cascade
);
select public.ensure_system_columns('price_rule_lines');
create index price_rule_lines_workspace on public.price_rule_lines (workspace_id);
create index price_rule_lines_owner on public.price_rule_lines
  (coalesce(product_id, level_id, office_id, desk_id, seat_id), unit) where active;
-- audience: who prices or books rentals, and who reads the finances; written only by its commands
select public.ensure_table_guards('public.price_rule_lines', array['manageBilling', 'viewFinances'], null);

-- a place that takes its parent's lines while it has none of its own: seat → table → office → level, never implicitly
create table public.price_rule_fallbacks (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  office_id uuid references public.offices(id) on delete cascade,
  desk_id uuid references public.desks(id) on delete cascade,
  seat_id uuid references public.seats(id) on delete cascade,
  check (num_nonnulls(office_id, desk_id, seat_id) = 1)
);
select public.ensure_system_columns('price_rule_fallbacks');
create unique index price_rule_fallbacks_place on public.price_rule_fallbacks (coalesce(office_id, desk_id, seat_id));
create index price_rule_fallbacks_workspace on public.price_rule_fallbacks (workspace_id);
-- audience: as the lines they point to
select public.ensure_table_guards('public.price_rule_fallbacks', array['manageBilling', 'viewFinances'], null);

-- whether the place [kind, id] is one of the business's own
create or replace function public.price_rule_place_ours(p_workspace_id uuid, p_kind text, p_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $fn$
  select coalesce(case p_kind
    when 'level' then exists (select 1 from public.levels x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'office' then exists (select 1 from public.offices x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'desk' then exists (select 1 from public.desks x where x.id = p_id and x.workspace_id = p_workspace_id)
    when 'seat' then exists (select 1 from public.seats x where x.id = p_id and x.workspace_id = p_workspace_id)
  end, false)
$fn$;
revoke execute on function public.price_rule_place_ours(uuid, text, uuid) from public, anon, authenticated;

-- a line's or a fallback's place is of its own business; the bands of one owner and unit never overlap
create or replace function public.price_rule_guard()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_row jsonb := to_jsonb(new);
  v_kind text;
  v_id uuid;
begin
  select k, (v_row ->> (k || '_id'))::uuid into v_kind, v_id
    from unnest(array['level', 'office', 'desk', 'seat']) k where v_row ->> (k || '_id') is not null;
  if v_kind is not null and not public.price_rule_place_ours(new.workspace_id, v_kind, v_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  if tg_table_name <> 'price_rule_lines' then return new; end if;
  if new.active then
    perform pg_advisory_xact_lock(hashtextextended('price_rule_lines:' || coalesce(new.product_id, new.level_id,
                                                   new.office_id, new.desk_id, new.seat_id)::text || ':' || new.unit, 0));
    if exists (select 1 from public.price_rule_lines o
                where o.id <> new.id and o.active and o.unit = new.unit
                  and (o.product_id, o.level_id, o.office_id, o.desk_id, o.seat_id)
                      is not distinct from (new.product_id, new.level_id, new.office_id, new.desk_id, new.seat_id)
                  and int4range(o.from_units, o.to_units + 1) && int4range(new.from_units, new.to_units + 1)) then
      raise exception 'the bands of one place and unit overlap' using errcode = 'DKK42', detail = 'price_band_overlap';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.price_rule_guard() from public, anon, authenticated;
create trigger price_rule_lines_guard before insert or update on public.price_rule_lines
  for each row execute function public.price_rule_guard();
create trigger price_rule_fallbacks_guard before insert or update on public.price_rule_fallbacks
  for each row execute function public.price_rule_guard();

-- ── the one quote ──────────────────────────────────────────────────────────────────────────────────────
-- The price of [p_from, p_to) by the lines of [p_kind, p_id] (product, level, office, desk or seat): in [p_unit] when the
-- booker chose a length in it, else the cheapest over every unit the owner prices. A place without lines of its own
-- takes its parent's only while a fallback row says so. Null when no line's band holds the count. The answer names the
-- line used and its owner. Read with the reader's own rights.
create or replace function public.price_rule_quote(p_workspace_id uuid, p_kind text, p_id uuid, p_from timestamptz,
                                                   p_to timestamptz, p_unit text default null)
returns jsonb
language plpgsql
stable
set search_path = public
as $fn$
declare
  v_kind text := p_kind;
  v_id uuid := p_id;
  v_tz text;
  v_rules jsonb;
  v_quote jsonb;
  v_owner uuid[];
begin
  if p_from is null or p_to is null or p_to <= p_from or p_id is null then return null; end if;
  select w.timezone, coalesce(w.booking_rules, '{}'::jsonb) into v_tz, v_rules
    from public.workspaces w where w.id = p_workspace_id;
  for i in 1..4 loop
    v_owner := array[case when v_kind = 'product' then v_id end, case when v_kind = 'level' then v_id end,
                     case when v_kind = 'office' then v_id end, case when v_kind = 'desk' then v_id end,
                     case when v_kind = 'seat' then v_id end];
    exit when exists (select 1 from public.price_rule_lines l
                       where l.workspace_id = p_workspace_id and l.active
                         and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id] is not distinct from v_owner);
    exit when v_kind not in ('seat', 'desk', 'office')
           or not exists (select 1 from public.price_rule_fallbacks f
                           where f.workspace_id = p_workspace_id and coalesce(f.seat_id, f.desk_id, f.office_id) = v_id);
    select k, p into v_kind, v_id from (
      select 'desk' k, s.desk_id p from public.seats s where v_kind = 'seat' and s.id = v_id
      union all select 'office', d.office_id from public.desks d where v_kind = 'desk' and d.id = v_id
      union all select 'level', o.level_id from public.offices o where v_kind = 'office' and o.id = v_id) up;
    exit when v_id is null;
  end loop;
  select jsonb_build_object('line_id', l.id, 'owner_kind', v_kind, 'owner_id', v_id, 'unit', l.unit, 'mode', l.mode,
                            'units', c.n, 'unit_price_minor', l.price_minor, 'amount_minor', a.amount,
                            'currency', l.currency)
    into v_quote
    from public.price_rule_lines l
    cross join lateral (select public.price_units_in(l.unit, p_from, p_to, v_tz, v_rules) as n) c
    cross join lateral (select case l.mode when 'flat' then l.price_minor else c.n * l.price_minor end as amount) a
   where l.workspace_id = p_workspace_id and l.active
     and array[l.product_id, l.level_id, l.office_id, l.desk_id, l.seat_id] is not distinct from v_owner
     and (p_unit is null or l.unit = p_unit)
     and c.n >= l.from_units and (l.to_units is null or c.n <= l.to_units)
   order by a.amount,
            array_position(array['hour', 'half_day', 'day', 'week', 'month', 'year', 'session', 'flat'], l.unit), l.id
   limit 1;
  return v_quote;
end;
$fn$;
revoke execute on function public.price_rule_quote(uuid, text, uuid, timestamptz, timestamptz, text) from public, anon;
grant execute on function public.price_rule_quote(uuid, text, uuid, timestamptz, timestamptz, text) to authenticated;

-- ── a place's lines, replaced whole; its fallback, on or off ───────────────────────────────────────────
create or replace function public.set_price_rule_lines_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_lines jsonb)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_line jsonb;
  v_revision int;
  v_currency text;
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41', detail = 'price_rule_place_unknown';
  end if;
  select coalesce(max(l.revision), 0) + 1 into v_revision from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id) = p_id;
  delete from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.level_id, l.office_id, l.desk_id, l.seat_id) = p_id;
  select w.currency_code into v_currency from public.workspaces w where w.id = p_workspace_id;
  for v_line in select * from jsonb_array_elements(coalesce(p_lines, '[]'::jsonb)) loop
    insert into public.price_rule_lines (workspace_id, level_id, office_id, desk_id, seat_id, unit, from_units, to_units,
                                         mode, price_minor, currency, revision)
    values (p_workspace_id, case when p_kind = 'level' then p_id end, case when p_kind = 'office' then p_id end,
            case when p_kind = 'desk' then p_id end, case when p_kind = 'seat' then p_id end, v_line ->> 'unit',
            coalesce((v_line ->> 'from_units')::int, 1), (v_line ->> 'to_units')::int,
            coalesce(v_line ->> 'mode', 'per_unit'), (v_line ->> 'price_minor')::bigint, v_currency, v_revision);
  end loop;
end;
$fn$;
revoke execute on function public.set_price_rule_lines_v1(uuid, text, uuid, jsonb) from public, anon;
grant execute on function public.set_price_rule_lines_v1(uuid, text, uuid, jsonb) to authenticated;

create or replace function public.set_price_rule_fallback_v1(p_workspace_id uuid, p_kind text, p_id uuid, p_on boolean)
returns void language plpgsql volatile security definer set search_path = public as $fn$
begin
  if auth.uid() is null or public.mcp_is_delegated() or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_kind not in ('office', 'desk', 'seat') or not public.price_rule_place_ours(p_workspace_id, p_kind, p_id) then
    raise exception 'an office, a table or a seat of this business' using errcode = 'DKK41',
          detail = 'price_rule_place_unknown';
  end if;
  delete from public.price_rule_fallbacks f
   where f.workspace_id = p_workspace_id and coalesce(f.office_id, f.desk_id, f.seat_id) = p_id;
  if p_on then
    insert into public.price_rule_fallbacks (workspace_id, office_id, desk_id, seat_id)
    values (p_workspace_id, case when p_kind = 'office' then p_id end, case when p_kind = 'desk' then p_id end,
            case when p_kind = 'seat' then p_id end);
  end if;
end;
$fn$;
revoke execute on function public.set_price_rule_fallback_v1(uuid, text, uuid, boolean) from public, anon;
grant execute on function public.set_price_rule_fallback_v1(uuid, text, uuid, boolean) to authenticated;

-- ── what a rental chose, and the line its charge used ──────────────────────────────────────────────────
-- audience: all row readers (the unit a rental was booked in is read with the booking)
alter table public.reservations add column if not exists rental_unit text
  check (rental_unit is null or public.price_unit_known(rental_unit));
-- audience: as the charge (the line that priced it)
alter table public.reservation_charges
  add column if not exists price_line_id uuid references public.price_rule_lines(id) on delete set null;
alter table public.reservation_charges drop constraint reservation_charges_unit_check,
  add constraint reservation_charges_unit_check check (public.price_unit_known(unit));

-- ── the fees a place had become its lines ──────────────────────────────────────────────────────────────
-- each rental fee is one line: its unit, from 1, open-ended, per unit. space_rental_fees stays until the owner drops it.
insert into public.price_rule_lines (workspace_id, office_id, level_id, unit, from_units, to_units, mode, price_minor,
                                     currency)
select f.workspace_id, f.office_id, f.level_id, f.unit, 1, null, 'per_unit', f.fee_cents, w.currency_code
  from public.space_rental_fees f
  join public.workspaces w on w.id = f.workspace_id
 where not exists (select 1 from public.price_rule_lines l
                    where l.unit = f.unit and l.office_id is not distinct from f.office_id
                      and l.level_id is not distinct from f.level_id and l.desk_id is null and l.seat_id is null);

-- the fees of an office or a level, replaced whole, are its lines of those units as well (from the live definition: the
-- lines are new; the refusals stay)
-- restates 1110: 9 of 28 lines change
create or replace function public.set_space_rental_fees_v1(p_workspace_id uuid, p_office_id uuid, p_level_id uuid, p_fees jsonb)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
declare
  v_fee jsonb;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing prices a rental' using errcode = 'DKN01';
  end if;
  if num_nonnulls(p_office_id, p_level_id) <> 1 then
    raise exception 'one office or one level' using errcode = 'DKK41';
  end if;
  if not exists (select 1 from public.offices o where o.id = p_office_id and o.workspace_id = p_workspace_id)
     and not exists (select 1 from public.levels l where l.id = p_level_id and l.workspace_id = p_workspace_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  delete from public.space_rental_fees f
   where f.workspace_id = p_workspace_id
     and (f.office_id = p_office_id or f.level_id = p_level_id);
  -- #4720 the place's lines of these units are replaced too: the charge prices by lines
  delete from public.price_rule_lines l
   where l.workspace_id = p_workspace_id and coalesce(l.office_id, l.level_id) = coalesce(p_office_id, p_level_id)
     and l.unit in ('half_day', 'hour', 'day');
  for v_fee in select * from jsonb_array_elements(coalesce(p_fees, '[]'::jsonb)) loop
    insert into public.space_rental_fees (workspace_id, office_id, level_id, unit, fee_cents)
    values (p_workspace_id, p_office_id, p_level_id, v_fee->>'unit', (v_fee->>'fee_cents')::bigint);
    insert into public.price_rule_lines (workspace_id, office_id, level_id, unit, price_minor, currency)
    values (p_workspace_id, p_office_id, p_level_id, v_fee->>'unit', (v_fee->>'fee_cents')::bigint,
            (select w.currency_code from public.workspaces w where w.id = p_workspace_id));
  end loop;
end;
$fn$;
revoke execute on function public.set_space_rental_fees_v1(uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.set_space_rental_fees_v1(uuid, uuid, uuid, jsonb) to authenticated;

-- ── a rental of any place: a level, an office, a table or a seat, for a length or a free span ─────────
create or replace function public.space_rental_book_v2(
  p_workspace_id uuid, p_request_id uuid, p_customer_id uuid, p_kind text, p_place_id uuid,
  p_starts_at timestamptz, p_unit text, p_units int, p_ends_at timestamptz
) returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_end timestamptz := p_ends_at;
  v_id uuid;
  v_charge public.reservation_charges;
begin
  if auth.uid() is null or not public.has_permission(p_workspace_id, 'manageBilling') then
    raise exception 'only someone who manages billing rents a place out' using errcode = 'DKN01';
  end if;
  if not public.feature_effective(p_workspace_id, 'spaceRental')
     or not public.feature_effective(p_workspace_id, 'billingCustomers') then
    raise exception 'renting out spaces is not switched on' using errcode = 'DKK40';
  end if;
  if p_unit is not null and not public.price_unit_known(p_unit) then
    raise exception 'a price unit nobody knows' using errcode = 'DKK41', detail = 'price_unit_unknown';
  end if;
  -- a length in a unit sets the end
  if p_unit is not null and p_units is not null then
    v_end := public.price_unit_span_end(p_unit, p_starts_at, p_units, p_workspace_id);
  end if;
  if p_kind not in ('level', 'office', 'desk', 'seat') or p_starts_at is null or v_end is null or v_end <= p_starts_at then
    raise exception 'one place, and an end after the start' using errcode = 'DKK41';
  end if;
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'space_rental_book',
    md5(jsonb_build_array(p_customer_id, p_kind, p_place_id, p_starts_at, p_unit, p_units, v_end)::text));
  if v_done is not null then return v_done; end if;
  if not exists (select 1 from public.billing_parties b
                  where b.workspace_id = p_workspace_id and b.member_id = p_customer_id and b.archived_at is null) then
    raise exception 'the customer is archived or not a billing customer here' using errcode = 'DKK39',
      detail = 'space_rental_customer_unknown';
  end if;
  if not public.price_rule_place_ours(p_workspace_id, p_kind, p_place_id) then
    raise exception 'the place is not of this business' using errcode = 'DKK41';
  end if;
  insert into public.reservations (workspace_id, member_id, level_id, office_id, desk_id, seat_id, starts_at, ends_at,
                                   status, rented, rental_unit)
  values (p_workspace_id, p_customer_id, case when p_kind = 'level' then p_place_id end,
          case when p_kind = 'office' then p_place_id end, case when p_kind = 'desk' then p_place_id end,
          case when p_kind = 'seat' then p_place_id end, p_starts_at, v_end, 'reserved', true, p_unit)
  returning id into v_id;
  -- the charge trigger priced it by the place's lines; none for this length refuses the rental whole
  select * into v_charge from public.reservation_charges c where c.reservation_id = v_id and c.reversed_at is null;
  if v_charge.id is null then
    raise exception 'the place has no rental price for this length' using errcode = 'DKK38',
      detail = 'space_rental_no_fee';
  end if;
  return public.command_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('reservation_id', v_id, 'ends_at', v_end, 'amount_cents', v_charge.amount_cents,
                       'unit', v_charge.unit, 'units', v_charge.units, 'price_line_id', v_charge.price_line_id));
end;
$fn$;
revoke execute on function public.space_rental_book_v2(uuid, uuid, uuid, text, uuid, timestamptz, text, int, timestamptz)
  from public, anon;
grant execute on function public.space_rental_book_v2(uuid, uuid, uuid, text, uuid, timestamptz, text, int, timestamptz)
  to authenticated;

-- ── the charge of a booking: a rented place is priced by its rate card ─────────────────────────────────
-- the rental branch quotes the place's lines (price_rule_quote) and names the line used; a rented seat is named by
-- itself; the lease branch is as it was (from the live definition)
-- restates 1110: 28 of 134 lines change
create or replace function public.reservation_room_charge()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $fn$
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
$fn$;
revoke execute on function public.reservation_room_charge() from public, anon, authenticated;

select public.set_deskilo_schema_version(1118);
