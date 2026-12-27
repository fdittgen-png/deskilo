-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.site_figures_v1(p_workspace_id uuid, p_from text, p_to text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
$function$
