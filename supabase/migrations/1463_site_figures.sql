-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (an app of the last release reads the figures of the whole business as before; it asks for no figure of a site)
--
-- The figures of the sites side by side, for whole months: income from bookings, rentals and classes, costs, used hours, and
-- the value of the goods of today. What names no place is "not placed" and is never spread.
--
--   * site_figures_v1 answers them. Each figure rests on the rows the figure of the business rests on, so that the sites and
--     what is not placed are the business, to the cent and to the minute.
--   * The used hours and the sales lines have one core each that does not round, which kpi_seat_capacity and
--     kpi_sales_quality read as well; their answers stay as they were.
--   * A figure stands in the answer only for whoever may read it for the whole business.

-- a definition with one passage replaced; null when the passage is not there exactly once
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- The time of [from, to) the hours were kept for, and the opening hours of the business within it.
create function public.kpi_capacity_open(p_workspace_id uuid, p_from timestamptz, p_to timestamptz,
                                         out covered tstzmultirange, out open_time tstzmultirange)
language plpgsql stable security definer set search_path = 'public' as $fn$
declare
  v_tz text; v_since timestamptz;
begin
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  select a.since into v_since from public.analytics_history a where a.workspace_id = p_workspace_id;
  v_since := coalesce(v_since, now());
  covered := case when greatest(p_from, v_since) < p_to
                    then tstzmultirange(tstzrange(greatest(p_from, v_since), p_to, '[)'))
                    else '{}'::tstzmultirange end;
  select coalesce(range_agg(tstzrange(
           (g.d + make_interval(mins => h.work_start_minutes)) at time zone v_tz,
           (g.d + make_interval(mins => h.work_end_minutes)) at time zone v_tz, '[)')
           * h.valid), '{}'::tstzmultirange) * covered
    into open_time
    from generate_series((p_from at time zone v_tz)::date::timestamp,
                         (p_to at time zone v_tz)::date::timestamp,
                         interval '1 day') g(d)
    join public.opening_hours_history h
      on h.workspace_id = p_workspace_id
     and h.valid && tstzrange(p_from, p_to, '[)')
   where h.work_end_minutes > h.work_start_minutes
     and extract(isodow from g.d)::int = any (h.open_weekdays)
     and not exists (select 1 from public.closure_days c
                      where c.workspace_id = p_workspace_id
                        and c.day = g.d::date);
end;
$fn$;
revoke execute on function public.kpi_capacity_open(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- Each seat with the time it was open, offered and reserved in [from, to), every booking of a place around it included;
-- raw_hours counts two bookings of one hour twice. Nothing is rounded.
create function public.kpi_capacity_seats(p_workspace_id uuid, p_from timestamptz, p_to timestamptz, p_level_id uuid,
                                          p_covered tstzmultirange, p_open tstzmultirange)
returns table (seat_id uuid, open_time tstzmultirange, offered tstzmultirange, reserved tstzmultirange, raw_hours numeric)
language sql stable security definer set search_path = 'public' as $fn$
  with scope as (
    select h.seat_id, h.desk_id, h.office_id, h.level_id,
           tstzmultirange(h.valid) * p_covered as held,
           case when h.blocked_from is null then '{}'::tstzmultirange
                else tstzmultirange(tstzrange(h.blocked_from, h.blocked_to, '[)'))
           end as blocked
      from public.seat_history h
     where h.workspace_id = p_workspace_id
       and h.valid && tstzrange(p_from, p_to, '[)')
       and (p_level_id is null or h.level_id = p_level_id)
  ), targets as (
    select r.starts_at, r.ends_at,
           case when t.reservation_id is null then r.seat_id else t.seat_id end as seat_id,
           case when t.reservation_id is null then r.desk_id else t.desk_id end as desk_id,
           case when t.reservation_id is null then r.office_id else t.office_id end as office_id,
           case when t.reservation_id is null then r.level_id else t.level_id end as level_id
      from public.reservations r
      left join lateral (
        select x.reservation_id, x.seat_id, x.desk_id, x.office_id, x.level_id
          from public.reservation_target_history x
         where x.reservation_id = r.id
         order by x.recorded_at desc, x.id desc limit 1) t on true
     where r.workspace_id = p_workspace_id
       and r.status in ('reserved', 'checked_in', 'completed')
       and r.starts_at < p_to and r.ends_at > p_from
  ), bound as (
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held as rng
      from targets tg
      join scope sc on tg.seat_id = sc.seat_id
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.desk_id = sc.desk_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.office_id = sc.office_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
    union all
    select sc.seat_id,
           tstzmultirange(tstzrange(tg.starts_at, tg.ends_at, '[)')) * sc.held
      from targets tg
      join scope sc on tg.level_id = sc.level_id
     where not coalesce(tg.seat_id = sc.seat_id, false)
       and not coalesce(tg.desk_id = sc.desk_id, false)
       and not coalesce(tg.office_id = sc.office_id, false)
  ), per_seat as (
    select sc.seat_id,
           range_agg(p_open * sc.held) as open_time,
           range_agg((p_open * sc.held) - sc.blocked) as offered
      from scope sc
     group by sc.seat_id
  ), bound_seat as (
    select b.seat_id, range_agg(b.rng) as reserved,
           sum(public.kpi_multirange_hours(b.rng)) as raw_hours
      from bound b
     group by b.seat_id
  ), measured as (
    select p.seat_id, p.open_time, p.offered,
           coalesce(bs.reserved, '{}'::tstzmultirange) as reserved,
           coalesce(bs.raw_hours, 0) as raw_hours
      from per_seat p
      left join bound_seat bs on bs.seat_id = p.seat_id
  )
  select m.seat_id, m.open_time, m.offered, m.reserved, m.raw_hours from measured m
$fn$;
revoke execute on function public.kpi_capacity_seats(uuid, timestamptz, timestamptz, uuid, tstzmultirange, tstzmultirange) from public, anon, authenticated;

-- Each office without a seat, with the opening hours it was booked in, as a whole or with its floor.
create function public.kpi_capacity_rooms(p_workspace_id uuid, p_level_id uuid, p_open tstzmultirange)
returns table (office_id uuid, level_id uuid, used tstzmultirange)
language sql stable security definer set search_path = 'public' as $fn$
  select o.id, o.level_id,
         coalesce((select range_agg(tstzrange(r.starts_at, r.ends_at, '[)'))
                     from public.reservations r
                    where r.workspace_id = p_workspace_id and (r.office_id = o.id or r.level_id = o.level_id)
                      and r.status in ('reserved', 'checked_in', 'completed')), '{}'::tstzmultirange) * p_open
    from public.offices o
   where o.workspace_id = p_workspace_id and (p_level_id is null or o.level_id = p_level_id)
     and not exists (select 1 from public.desks d join public.seats s on s.desk_id = d.id where d.office_id = o.id)
$fn$;
revoke execute on function public.kpi_capacity_rooms(uuid, uuid, tstzmultirange) from public, anon, authenticated;

-- restates 0809: 4 of 110 lines change
create or replace function public.kpi_seat_capacity(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone, p_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
as $fn$
declare
  v_tz text; v_since timestamptz; v_covered tstzmultirange; v_open tstzmultirange;
  v_seats int; v_physical numeric; v_offered numeric; v_reserved numeric;
  v_outside numeric; v_overlap numeric; v_unattributed int;
  v_rooms int; v_room_offered numeric; v_room_reserved numeric;
  v_quality text[] := '{}'; v_reasons text[] := '{}';
begin
  if p_from is null or p_to is null or p_to <= p_from
     or p_to - p_from > make_interval(days => (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int) then
    raise exception 'the KPI period must be [from, to) with from < to, at most % days', (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int
      using errcode = '22023';
  end if;
  if not public.kpi_readable(p_workspace_id, 'capacity.seat_utilisation') then
    raise exception 'not allowed to read the capacity figures of this workspace'
      using errcode = '42501';
  end if;
  if not public.feature_effective(p_workspace_id, 'capacityKpi') then
    raise exception 'the capacity KPI is not enabled for this workspace'
      using errcode = '42501';
  end if;
  if p_level_id is not null and ((not exists (
       select 1 from public.levels l
        where l.id = p_level_id and l.workspace_id = p_workspace_id)
     and not exists (
       select 1 from public.seat_history h
        where h.level_id = p_level_id and h.workspace_id = p_workspace_id))
     -- #4144 -- a level the caller may not see is an unknown level
     or (exists (select 1 from public.levels l
                    where l.id = p_level_id and l.workspace_id = p_workspace_id)
         and not public.level_visible(p_level_id))) then
    raise exception 'unknown level for this workspace' using errcode = '22023';
  end if;
  select w.timezone into v_tz from public.workspaces w where w.id = p_workspace_id;
  select a.since into v_since from public.analytics_history a
   where a.workspace_id = p_workspace_id;
  v_since := coalesce(v_since, now());
  select c.covered, c.open_time into v_covered, v_open from public.kpi_capacity_open(p_workspace_id, p_from, p_to) c;
  select count(*)::int,
         coalesce(sum(public.kpi_multirange_hours(m.open_time)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved * m.offered)), 0),
         coalesce(sum(public.kpi_multirange_hours(m.reserved - m.offered)), 0),
         coalesce(sum(m.raw_hours - public.kpi_multirange_hours(m.reserved)), 0)
    into v_seats, v_physical, v_offered, v_reserved, v_outside, v_overlap
    from public.kpi_capacity_seats(p_workspace_id, p_from, p_to, p_level_id, v_covered, v_open) m;
  select count(*)::int, count(*) * public.kpi_multirange_hours(v_open), coalesce(sum(public.kpi_multirange_hours(rm.used)), 0)
    into v_rooms, v_room_offered, v_room_reserved
    from public.kpi_capacity_rooms(p_workspace_id, p_level_id, v_open) rm;
  select count(*)::int into v_unattributed
    from public.reservations r
   where r.workspace_id = p_workspace_id and p_level_id is null
     and r.status in ('reserved', 'checked_in', 'completed')
     and r.starts_at < p_to and r.ends_at > p_from
     and num_nonnulls(r.seat_id, r.desk_id, r.office_id, r.level_id) = 0
     and not exists (select 1 from public.reservation_target_history x
                      where x.reservation_id = r.id);
  if v_covered = '{}'::tstzmultirange then
    v_quality := v_quality || 'not_recorded'::text;
    v_reasons := v_reasons || 'history_not_recorded_before'::text;
  elsif v_offered = 0 then
    v_quality := v_quality || 'not_applicable'::text;
    v_reasons := v_reasons || 'no_offered_capacity'::text;
  elsif v_reserved = 0 then
    v_quality := v_quality || 'known_zero'::text;
  end if;
  if p_from < v_since and v_covered <> '{}'::tstzmultirange then
    v_quality := v_quality || 'partial'::text;
    v_reasons := v_reasons || 'history_not_recorded_before'::text;
  end if;
  if v_unattributed > 0 then
    if not ('partial' = any (v_quality)) then
      v_quality := v_quality || 'partial'::text;
    end if;
    v_reasons := v_reasons || 'unattributed_reservations'::text;
  end if;
  if v_outside > 0 then
    v_reasons := v_reasons || 'reserved_outside_offered_hours'::text;
  end if;
  if v_overlap > 0 then
    v_reasons := v_reasons || 'overlapping_reservations'::text;
  end if;
  if v_rooms > 0 and p_from < now() then
    v_reasons := v_reasons || 'rooms_current_structure'::text;
  end if;
  return jsonb_build_object(
    'kpi', 'capacity.seat_utilisation', 'version', 1,
    'from', p_from, 'to', p_to, 'timezone', v_tz, 'level_id', p_level_id,
    'history_since', v_since,
    'seats', v_seats,
    'physical_seat_hours', round(v_physical, 2),
    'offered_seat_hours', round(v_offered, 2),
    'reserved_seat_hours', round(v_reserved, 2),
    'reserved_outside_offered_seat_hours', round(v_outside, 2),
    'overlapping_seat_hours', round(v_overlap, 2),
    'rooms_without_seats', v_rooms,
    'offered_room_hours', round(v_room_offered, 2),
    'reserved_room_hours', round(v_room_reserved, 2),
    'unattributed_reservations', v_unattributed,
    'quality', to_jsonb(v_quality),
    'reasons', to_jsonb(v_reasons),
    'computed_at', now())
    || public.kpi_resource_counts(p_workspace_id, p_from, p_to, p_level_id);
end
$fn$;

-- Every sales line of the invoices of some months, with its amount net and gross and the charge of the booking it is for. A
-- line without its net is split by its own rate; one whose rate is missing or unreadable has no net.
create function public.kpi_sales_lines(p_workspace_id uuid, p_from text, p_to text)
returns table (invoice_id uuid, member_id uuid, period text, currency text, kind text, label text, gross bigint, net bigint, charge_id uuid)
language sql stable security definer set search_path = 'public' as $fn$
  select i.id, i.member_id, i.period, upper(coalesce(i.currency, w.currency_code)), coalesce(nullif(l ->> 'kind', ''), 'other'),
         btrim(coalesce(l ->> 'label', '')), (l ->> 'amount_cents')::bigint,
         coalesce((l ->> 'net_cents')::bigint,
                  case when (l ->> 'vat_percent') ~ '^[0-9]+(\.[0-9]+)?$'
                       then public.vat_split_net((l ->> 'amount_cents')::bigint, (l ->> 'vat_percent')::numeric) end),
         case when l ->> 'reservation_charge_id' ~ '^[0-9a-fA-F]{8}(-[0-9a-fA-F]{4}){3}-[0-9a-fA-F]{12}$'
              then (l ->> 'reservation_charge_id')::uuid end
    from public.invoices i
    join public.workspaces w on w.id = i.workspace_id
    cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array' then i.lines else '[]'::jsonb end) l
   where i.workspace_id = p_workspace_id and i.voided_at is null and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce(l ->> 'kind', '') not in ('payment', 'expense', 'settled_invoice')
$fn$;
revoke execute on function public.kpi_sales_lines(uuid, text, text) from public, anon, authenticated;

-- kpi_sales_quality reads its lines there
do $patch$
declare
  v_def text := pg_get_functiondef('public.kpi_sales_quality(uuid,text,text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $old$  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', i.id, 'period', i.period,
           'currency', upper(coalesce(i.currency, v_currency)),
           'kind', coalesce(nullif(l ->> 'kind', ''), 'other'),
           'label', btrim(coalesce(l ->> 'label', '')),
           'gross', (l ->> 'amount_cents')::bigint,
           -- A line without its net is split by its own rate; an explicit 0
           -- is a rate, a missing or unreadable one leaves the net unknown.
           'net', coalesce((l ->> 'net_cents')::bigint,
                           case when (l ->> 'vat_percent') ~ '^[0-9]+(\.[0-9]+)?$'
                                then public.vat_split_net((l ->> 'amount_cents')::bigint,
                                                          (l ->> 'vat_percent')::numeric) end))), '[]'::jsonb)
    into v_lines
    from public.invoices i
    cross join lateral jsonb_array_elements(case when jsonb_typeof(i.lines) = 'array'
                                                 then i.lines else '[]'::jsonb end) l
   where i.workspace_id = p_workspace_id and i.voided_at is null
     and i.kind <> 'settlement' and i.period between p_from and p_to
     and coalesce(l ->> 'kind', '') not in ('payment', 'expense', 'settled_invoice');$old$, $new$  select coalesce(jsonb_agg(jsonb_build_object(
           'invoice_id', s.invoice_id, 'period', s.period, 'currency', s.currency, 'kind', s.kind,
           'label', s.label, 'gross', s.gross, 'net', s.net)), '[]'::jsonb)
    into v_lines
    from public.kpi_sales_lines(p_workspace_id, p_from, p_to) s;$new$);
  if v_def is null then raise exception 'kpi_sales_quality: the lines are not where they were'; end if;
  execute v_def;
end $patch$;

-- The floors the places of some bookings are on, with the day each booking begins: one row for every place a booking was made
-- for, the latest named so. A place that was deleted since answers with the floor it was on.
create function public.booking_floors(p_workspace_id uuid, p_bookings uuid[])
returns table (reservation_id uuid, day date, floor_id uuid, latest boolean)
language sql stable security definer set search_path = 'public' as $fn$
  with asked as materialized (
    select r.id, (r.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day, t.kind, t.place_id, t.latest
      from (select distinct b.id from unnest(p_bookings) b(id)) q
      join public.reservations r on r.id = q.id and r.workspace_id = p_workspace_id
      join public.workspaces w on w.id = r.workspace_id
      cross join lateral (
        select case when x.level_id is not null then 'level' when x.office_id is not null then 'office'
                    when x.desk_id is not null then 'desk' else 'seat' end as kind,
               coalesce(x.level_id, x.office_id, x.desk_id, x.seat_id) as place_id,
               row_number() over (order by x.recorded_at desc, x.id desc) = 1 as latest
          from (select h.level_id, h.office_id, h.desk_id, h.seat_id, h.recorded_at, h.id
                  from public.reservation_target_history h where h.reservation_id = r.id
                union all
                select r.level_id, r.office_id, r.desk_id, r.seat_id, r.created_at, r.id
                 where not exists (select 1 from public.reservation_target_history h where h.reservation_id = r.id)) x) t
  ), placed as materialized (
    -- each place is looked up once, however often it was booked
    select p.kind, p.place_id,
           coalesce((select c.id from public.place_chain(p.kind, p.place_id) c where c.kind = 'level'),
                    (select h.level_id from public.seat_history h
                      where h.workspace_id = p_workspace_id
                        and p.place_id = case p.kind when 'seat' then h.seat_id when 'desk' then h.desk_id when 'office' then h.office_id end
                      order by lower(h.valid) desc limit 1)) as floor_id
      from (select distinct a.kind, a.place_id from asked a where a.place_id is not null) p
  )
  select a.id, a.day, p.floor_id, a.latest
    from asked a left join placed p on p.kind = a.kind and p.place_id = a.place_id
$fn$;
revoke execute on function public.booking_floors(uuid, uuid[]) from public, anon, authenticated;

-- The figures of the sites that are open to the caller. Each asks for the functions and rights of the place that shows it for
-- the whole business: bookings as kpi_sales_quality, rentals as the page of the rentals, classes as kpi_session_sales, costs as
-- kpi_cost_allocation, hours as kpi_seat_capacity, goods as stock_valuation_v1.
create function public.site_figures_open(p_workspace_id uuid) returns text[]
language sql stable security definer set search_path = 'public' as $fn$
  select coalesce(array_agg(f.figure), '{}')
    from (values
      ('bookings', array['workspaceStatus'],
       public.kpi_readable(p_workspace_id, 'sales.revenue_by_kind') and public.kpi_readable(p_workspace_id, 'sales.room_margin')),
      ('rentals', array['spaceRental', 'moneyTab'], public.has_permission(p_workspace_id, 'manageBilling')),
      ('classes', array['workspaceOverview', 'sessions'],
       public.kpi_readable(p_workspace_id, 'sessions.sales_invoiced') and public.kpi_readable(p_workspace_id, 'sessions.sales_received')
       and public.kpi_readable(p_workspace_id, 'sessions.value')),
      ('costs', array['purchaseAnalytics'], public.kpi_readable(p_workspace_id, 'finance.cost_allocation')),
      ('hours', array['capacityKpi'], public.kpi_readable(p_workspace_id, 'capacity.seat_utilisation')),
      ('goods', array['stockManagement'],
       public.stock_sees_cost(p_workspace_id)
       and (public.has_permission(p_workspace_id, 'viewStock') or public.has_permission(p_workspace_id, 'manageStock'))
       and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'))
    ) f(figure, functions, allowed)
   where f.allowed and (select bool_and(public.feature_effective(p_workspace_id, k)) from unnest(f.functions) k)
$fn$;
revoke execute on function public.site_figures_open(uuid) from public, anon, authenticated;

-- The figures of each site for whole months, and what is not placed. The site is the one the floor had on the day a booking
-- begins, a class is held, an hour is used or a cost is dated; goods are those of today where their storage place stands.
--   bookings  net, by the month of the invoice: the usage, the supplements and the booked rooms on it. A line that sums up a
--             month stands at a site only when every booking of that person in that month was there.
--   rentals   with VAT, by the month the rental begins; classes with VAT, by the day of the class; costs as they are allocated.
--   hours     the seat hours reserved within the offered hours; room_hours those of the offices without a seat.
-- A figure that is not open to the caller is left out; without any the read is refused.
create function public.site_figures_v1(p_workspace_id uuid, p_from text, p_to text)
returns jsonb language plpgsql stable security definer set search_path = 'public' as $fn$
declare
  v_open text[]; v_currency text; v_tz text;
  v_start date; v_end date; v_from timestamptz; v_to timestamptz;
  v_days constant int := (public.setting_value(null, 'kpi.capacity_range_days') #>> '{}')::int;
  v_covered tstzmultirange; v_hours tstzmultirange;
  v_taken date; v_figures jsonb; v_sites jsonb;
begin
  if auth.uid() is null or public.mcp_is_delegated() or public.feature_effective(p_workspace_id, 'multiSite') is not true then
    perform public.refuse('DKN01', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read the figures of the sites');
  end if;
  v_open := public.site_figures_open(p_workspace_id);
  if cardinality(v_open) = 0 then
    perform public.refuse('DKN01', '{"reason": "not_allowed"}'::jsonb, 'not allowed to read the figures of the sites');
  end if;
  if p_from is null or p_to is null or p_from !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_to !~ '^[0-9]{4}-(0[1-9]|1[0-2])$' or p_from > p_to then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'the figures of the sites ask for whole months, the first not after the last');
  end if;
  v_start := to_date(p_from, 'YYYY-MM');
  v_end := (to_date(p_to, 'YYYY-MM') + interval '1 month')::date;
  if v_end - v_start > v_days then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'span', 'max', v_days), 'the period is too long');
  end if;
  select upper(coalesce(w.currency_code, '')), coalesce(nullif(w.timezone, ''), 'UTC') into v_currency, v_tz
    from public.workspaces w where w.id = p_workspace_id;
  v_from := v_start::timestamp at time zone v_tz;
  v_to := v_end::timestamp at time zone v_tz;
  if 'hours' = any(v_open) then
    select c.covered, c.open_time into v_covered, v_hours from public.kpi_capacity_open(p_workspace_id, v_from, v_to) c;
  end if;

  with spans as materialized (
    select s.floor_id, s.from_day, s.until_day, s.site_id from public.floor_site_spans(p_workspace_id) s
  ), sales as materialized (
    select l.*, l.kind in ('overage', 'accessories', 'level', 'office', 'desk') as of_month
      from public.kpi_sales_lines(p_workspace_id, p_from, p_to) l
     where 'bookings' = any(v_open) and (l.charge_id is not null or l.kind in ('overage', 'accessories', 'level', 'office', 'desk'))
  ), charges as materialized (
    -- a rental names a line of the price list; a booked room names what the business pays for the room
    select c.id, c.reservation_id, c.amount_cents, c.reversed_at is null and c.period between p_from and p_to as counts,
           coalesce(r.rented, c.price_line_id is not null) as rented, upper(coalesce(i.currency, v_currency)) as currency
      from public.reservation_charges c
      left join public.reservations r on r.id = c.reservation_id and r.workspace_id = c.workspace_id
      left join public.invoices i on i.id = c.invoice_id and i.workspace_id = c.workspace_id
     where c.workspace_id = p_workspace_id
       and (('rentals' = any(v_open) and c.period between p_from and p_to) or c.id in (select s.charge_id from sales s))
  ), month_bookings as materialized (
    select m.member_id, m.period, r.id
      from (select distinct s.member_id, s.period from sales s where s.of_month) m
      join public.reservations r on r.workspace_id = p_workspace_id and r.member_id = m.member_id
       and r.starts_at >= to_date(m.period, 'YYYY-MM')::timestamp at time zone v_tz
       and r.starts_at < (to_date(m.period, 'YYYY-MM') + interval '1 month') at time zone v_tz
  ), booked as materialized (
    select b.reservation_id, b.latest, s.site_id
      from public.booking_floors(p_workspace_id, array(select c.reservation_id from charges c where c.reservation_id is not null
                                                       union select m.id from month_bookings m)) b
      left join spans s on s.floor_id = b.floor_id and b.day >= s.from_day and b.day < s.until_day
  ), month_site as (
    -- one site for all bookings of a person in a month, or none
    select m.member_id, m.period,
           case when count(*) = count(b.site_id) and count(distinct b.site_id) = 1 then (array_agg(b.site_id))[1] end as site_id
      from month_bookings m join booked b on b.reservation_id = m.id group by m.member_id, m.period
  ), classes as materialized (
    select f.currency, f.amount_minor, f.open, (s.starts_at at time zone v_tz)::date as day, r.place_kind, r.place_id
      from public.session_sale_facts(p_workspace_id, v_from, v_to) f
      left join public.sessions s on s.workspace_id = p_workspace_id and s.id = f.session_ids[1]
      left join public.session_rooms r on r.workspace_id = p_workspace_id and r.id = s.room_id
     where 'classes' = any(v_open) and f.measure = 'value'
  ), costs as materialized (
    select ls.dated, upper(ls.currency) as currency, ls.resource_kind, ls.resource_id::uuid as resource_id,
           ls.outcome in ('rule', 'placed', 'site') as placed, ls.minor, case when ls.line_first then ls.cost else 0 end as cost
      from public.cost_allocation_line_shares(p_workspace_id, v_start, v_end - 1) ls
     where 'costs' = any(v_open)
  ), kept as materialized (
    -- what lies at each real place today, of lots whose cost is known; a lot of which nothing is left in all counts nothing
    select q.item_id, q.variant_id, q.lot_id, q.place_id, sum(q.quantity) as quantity
      from (select m.item_id, m.variant_id, m.lot_id, x.place_id, x.sign * m.quantity as quantity
              from public.stock_movements m
              cross join lateral (values (m.to_location_id, 1), (m.from_location_id, -1)) x(place_id, sign)
              join public.stock_locations l on l.id = x.place_id
              join public.stock_location_kinds k on k.key = l.kind and not k.virtual
             where 'goods' = any(v_open) and m.workspace_id = p_workspace_id and m.occurred_at <= now()) q
     group by q.item_id, q.variant_id, q.lot_id, q.place_id
  ), stands as materialized (
    select k.place_id, s.kind, s.id
      from (select distinct x.place_id from kept x) k cross join lateral public.stock_place_stands(k.place_id) s
  ), floors as materialized (
    -- the floor of each place that is named, looked up once
    select p.kind, p.id, (select c.id from public.place_chain(p.kind, p.id) c where c.kind = 'level') as floor_id
      from (select c.place_kind as kind, c.place_id as id from classes c where c.place_id is not null
            union select c.resource_kind, c.resource_id from costs c where c.placed and c.resource_kind <> 'site'
            union select s.kind, s.id from stands s where s.kind <> 'site') p
  ), goods as (
    -- the quantities of a lot by site, valued one after the other so that the parts are the rounded value of the lot
    select g.site_id, round(g.upto * g.unit) - round((g.upto - g.quantity) * g.unit) as amount
      from (select h.site_id, h.quantity, l.total_cost_minor::numeric / l.quantity_received as unit,
                   sum(h.quantity) over (partition by h.item_id, h.variant_id, h.lot_id order by h.site_id nulls last) as upto,
                   sum(h.quantity) over (partition by h.item_id, h.variant_id, h.lot_id) as whole
              from (select k.item_id, k.variant_id, k.lot_id, coalesce(case when t.kind = 'site' then t.id end, s.site_id) as site_id,
                           sum(k.quantity) as quantity
                      from kept k
                      left join stands t on t.place_id = k.place_id
                      left join floors f on f.kind = t.kind and f.id = t.id
                      left join spans s on s.floor_id = f.floor_id and public.workspace_today(p_workspace_id) >= s.from_day
                                       and public.workspace_today(p_workspace_id) < s.until_day
                     group by 1, 2, 3, 4) h
              join public.stock_lots l on l.id = h.lot_id and l.workspace_id = p_workspace_id and l.cost_state = 'known') g
     where g.whole <> 0
  ), seat_use as materialized (
    select u.seat_id, u.reserved * u.offered as used
      from public.kpi_capacity_seats(p_workspace_id, v_from, v_to, null, v_covered, v_hours) u
     where 'hours' = any(v_open)
  ), rooms as materialized (
    select o.level_id, o.used from public.kpi_capacity_rooms(p_workspace_id, null, v_hours) o where 'hours' = any(v_open)
  ), span_times as materialized (
    select s.floor_id, s.site_id, tstzmultirange(tstzrange(s.from_day::timestamp at time zone v_tz, s.until_day::timestamp at time zone v_tz)) as held
      from spans s where s.site_id is not null
  ), used as (
    select 'hours' as figure, null::uuid as site_id, public.kpi_multirange_hours(t.used) as hours from seat_use t where t.used <> '{}'
    union all
    select 'hours', p.site_id, public.kpi_multirange_hours(t.used * tstzmultirange(h.valid) * p.held)
      from seat_use t join public.seat_history h on h.workspace_id = p_workspace_id and h.seat_id = t.seat_id
      join span_times p on p.floor_id = h.level_id
     where t.used <> '{}'
    union all
    select 'room_hours', null, public.kpi_multirange_hours(o.used) from rooms o
    union all
    select 'room_hours', p.site_id, public.kpi_multirange_hours(o.used * p.held) from rooms o join span_times p on p.floor_id = o.level_id
  ), amounts as (
    -- one row for every amount: of a site, or of none. partly: something of the figure has no amount
    select 'bookings' as figure, s.currency, case when s.of_month then m.site_id else b.site_id end as site_id, s.net::numeric as amount, s.net is null as partly
      from sales s
      left join charges c on c.id = s.charge_id
      left join booked b on b.reservation_id = c.reservation_id and b.latest
      left join month_site m on m.member_id = s.member_id and m.period = s.period
     where s.of_month or not coalesce(c.rented, false)
    union all
    select 'rentals', c.currency, b.site_id, c.amount_cents, false
      from charges c left join booked b on b.reservation_id = c.reservation_id and b.latest
     where c.rented and c.counts and 'rentals' = any(v_open)
    union all
    select 'classes', c.currency, s.site_id, c.amount_minor, coalesce(c.open, false)
      from classes c
      left join floors f on f.kind = c.place_kind and f.id = c.place_id
      left join spans s on s.floor_id = f.floor_id and c.day >= s.from_day and c.day < s.until_day
    union all
    select 'costs', c.currency, x.site_id, x.amount, false
      from costs c
      left join floors f on f.kind = c.resource_kind and f.id = c.resource_id
      left join spans s on s.floor_id = f.floor_id and c.dated >= s.from_day and c.dated < s.until_day
      cross join lateral (select case when c.placed then case when c.resource_kind = 'site' then c.resource_id else s.site_id end end as site_id) p
      -- the whole line is not placed, less each part that stands at a site
      cross join lateral (values (null::uuid, c.cost::numeric - case when p.site_id is null then 0 else c.minor end),
                                 (p.site_id, case when p.site_id is null then 0 else c.minor end)) x(site_id, amount)
    union all
    select 'goods', v_currency, g.site_id, g.amount, false from goods g
    union all
    select 'goods', v_currency, null, 0, true
     where exists (select 1 from kept k left join public.stock_lots l on l.id = k.lot_id and l.workspace_id = p_workspace_id
                    where l.cost_state is distinct from 'known'
                    group by k.item_id, k.variant_id, k.lot_id having sum(k.quantity) <> 0)
    union all
    select u.figure, null, u.site_id, round(u.hours * 3600, 6), false from used u
    union all
    select u.figure, null, null, -round(u.hours * 3600, 6), false from used u where u.site_id is not null
  ), sums as (
    select a.figure, coalesce(a.currency, '') as currency, a.site_id, coalesce(sum(a.amount), 0) as amount, bool_or(a.partly) as partly
      from amounts a group by 1, 2, 3
  ), whole as (
    select s.figure, s.currency, sum(s.amount) as total, coalesce(sum(s.amount) filter (where s.site_id is null), 0) as not_placed, bool_or(s.partly) as partly,
           coalesce(jsonb_agg(jsonb_build_object('site_id', s.site_id, 'amount', trim_scale(s.amount)::text) order by s.site_id)
                      filter (where s.site_id is not null and s.amount <> 0), '[]') as sites
      from sums s group by s.figure, s.currency
  ), shown as (
    -- an open figure without any row is a zero of the business, except the hours of rooms, which stand only where there are such rooms
    select f.figure, bool_or(coalesce(w.partly, false)) as partly,
           jsonb_agg(jsonb_build_object('currency', nullif(coalesce(w.currency, case when f.figure = 'hours' then '' else v_currency end), ''),
                                        'total', trim_scale(coalesce(w.total, 0))::text, 'not_placed', trim_scale(coalesce(w.not_placed, 0))::text,
                                        'sites', coalesce(w.sites, '[]')) order by w.currency) as parts
      from (select unnest(v_open) as figure union select w.figure from whole w) f left join whole w on w.figure = f.figure
     group by f.figure
  )
  select (select jsonb_object_agg(s.figure, jsonb_build_object('partly', s.partly, 'parts', s.parts)) from shown s),
         (select coalesce(jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'gone', x.gone) order by x.gone, x.is_default desc, x.name, x.id), '[]')
            from (select t.id, t.name, t.is_default, false as gone from public.sites t where t.workspace_id = p_workspace_id
                  union all
                  -- a site that was deleted stands with what it had, under the name it had
                  select g.site_id, coalesce((select max(h.site_name) from public.level_sites h
                                               where h.workspace_id = p_workspace_id and h.belongs_to = g.site_id), ''), false, true
                    from (select distinct s.site_id from sums s where s.site_id is not null and s.amount <> 0) g
                   where not exists (select 1 from public.sites t where t.id = g.site_id and t.workspace_id = p_workspace_id)) x)
    into v_figures, v_sites;

  select max(s.taken_over_on) into v_taken from public.floor_site_spans(p_workspace_id) s;
  return jsonb_build_object('from', p_from, 'to', p_to, 'timezone', v_tz, 'currency', v_currency,
    -- the period begins before the sites of the floors were kept: until then a floor counts at the site it had that day
    'taken_over_on', case when v_start < v_taken then v_taken end,
    'not_over', v_to > now(), 'sites', v_sites, 'figures', v_figures, 'computed_at', now());
end;
$fn$;
revoke execute on function public.site_figures_v1(uuid, text, text) from public, anon;
grant execute on function public.site_figures_v1(uuid, text, text) to authenticated;

select public.set_deskilo_schema_version(1463);
