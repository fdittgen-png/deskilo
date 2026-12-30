-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_months_extra_half_days(p_workspace_id uuid, p_members uuid[], p_periods text[])
 RETURNS TABLE(member_id uuid, period text, extra_half_days integer)
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
-- #3967 -- the extra half-days of many member-months in one pass, by the
-- rules member_statement applies to one: the counted half-day slots (or, by
-- the hour, the half-day equivalents of each day), less the included
-- half-days of the month (the share of the period, the terms frozen by its
-- invoice, a pause, nothing before the member joined), less the credits used
-- in it. [p_members] and [p_periods] are read pairwise.
declare
  v_tz text;
  v_open int[];
  v_rules jsonb;
  v_gran text;
  v_half_minutes numeric;
  v_two_from date;
begin
  select w.timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(w.booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5]),
         w.booking_rules, w.whole_day_counts_two_from
    into v_tz, v_open, v_rules, v_two_from
    from public.workspaces w where w.id = p_workspace_id;
  v_gran := v_rules->>'granularity';
  v_half_minutes := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;

  return query
  with pairs as (
    select distinct t.m, t.p,
           -- #5246: the month from local midnight to local midnight, as member_month_units reads it
           (to_date(t.p || '-01', 'YYYY-MM-DD')::timestamp at time zone v_tz) as ps,
           ((to_date(t.p || '-01', 'YYYY-MM-DD') + make_interval(months => 1)) at time zone v_tz) as pe,
           to_date(t.p || '-01', 'YYYY-MM-DD') as first
      from unnest(p_members, p_periods) as t(m, p)
     where t.m is not null and t.p is not null
  ),
  mem as (
    select pr.*, mb.joined_at, mb.subscription_pct, mb.status
      from pairs pr
      join public.members mb on mb.id = pr.m and mb.workspace_id = p_workspace_id
  ),
  counted as (
    select mm.m, mm.p, mm.first, r as res
      from mem mm
      join public.reservations r
        on r.member_id = mm.m
       and r.status in ('reserved', 'checked_in', 'completed')
       -- by halves a booking belongs to the months of its days, by the hour to the one it begins in
       and r.starts_at < mm.pe and (r.starts_at >= mm.ps or (v_gran is distinct from 'hours' and r.ends_at > mm.ps))
     where public.reservation_counts_for_usage(r, v_rules, v_tz)
       and public.reservation_uses_seat_quota(r)
  ),
  slots as (
    select u.m, u.p, sum(u.units)::int as used
      from (select c.m, c.p, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
              from counted c
              cross join lateral public.booking_days((c.res).starts_at, (c.res).ends_at, v_tz, v_two_from) d
             where d.day >= c.first and d.day < c.first + make_interval(months => 1)
             group by c.m, c.p, d.day) u
     group by u.m, u.p
  ),
  hours as (
    select d.m, d.p, coalesce(sum(least(2, greatest(1, ceil(d.day_minutes / v_half_minutes)::int))), 0)::int as used
      from (select c.m, c.p, date_trunc('day', (c.res).starts_at at time zone v_tz)::date as day,
                   sum(extract(epoch from ((c.res).ends_at - (c.res).starts_at)) / 60.0) as day_minutes
              from counted c group by c.m, c.p, 3) d
     group by d.m, d.p
  ),
  open_days as (
    select f.first, count(*)::int as n
      from (select distinct mm.first from mem mm) f
      cross join lateral generate_series(f.first, (f.first + make_interval(months => 1, days => -1))::date,
                                         make_interval(days => 1)) d
     where extract(isodow from d)::int = any(v_open)
       and not exists (select 1 from public.closure_days cd
                        where cd.workspace_id = p_workspace_id and cd.day = d::date)
     group by f.first
  ),
  included as (
    select mm.m, mm.p, mm.ps, mm.pe,
           mm.p < to_char(mm.joined_at at time zone v_tz, 'YYYY-MM') as before_joining,
           case
             when public.member_period_invoiced(mm.m, mm.first)
                  and (public.member_frozen_terms(mm.m, mm.first)).id is not null
               then (public.member_frozen_terms(mm.m, mm.first)).included_half_days
             when public.member_period_invoiced(mm.m, mm.first)
               then ceil(coalesce(od.n, 0) * 2
                         * public.member_pct_in(mm.m, mm.first, coalesce(mm.subscription_pct, 100)) / 100.0)::int
             when public.member_paused_on(mm.m, mm.first, mm.status) then 0
             else ceil(coalesce(od.n, 0) * 2
                       * public.member_pct_in(mm.m, mm.first, coalesce(mm.subscription_pct, 100)) / 100.0)::int
           end as half_days
      from mem mm left join open_days od on od.first = mm.first
  )
  select i.m, i.p,
         case when i.before_joining then 0
              else public.member_units_charged(i.m, i.p,
                     coalesce(case when v_gran = 'hours' then h.used else s.used end, 0)
                     - i.half_days
                     - public.member_credit_uses_in_period(i.m, i.ps, i.pe))
         end
    from included i
    left join slots s on s.m = i.m and s.p = i.p
    left join hours h on h.m = i.m and h.p = i.p;
end;
$function$
