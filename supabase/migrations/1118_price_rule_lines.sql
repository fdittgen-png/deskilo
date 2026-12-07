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
-- ÷ 12, rounded up. flat and session: 1. An empty span holds 0; an unknown unit has no count (null).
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
-- half-day lengths), at which the span holds n. flat and session have no length (null).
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
  if not public.price_unit_known(p_unit) or p_from is null or p_n is null or p_n < 1
     or p_unit in ('flat', 'session') then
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
            from generate_series(v_s::date::timestamp, (v_s::date + p_n + 1)::timestamp, interval '1 day') g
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

select public.set_deskilo_schema_version(1118);
