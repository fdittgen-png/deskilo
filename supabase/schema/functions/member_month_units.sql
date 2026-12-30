-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_month_units(p_member_id uuid, p_period text, OUT period_start timestamp with time zone, OUT period_end timestamp with time zone, OUT open_days integer, OUT used_units integer, OUT included_units integer, OUT extended_units integer)
 RETURNS record
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_open int[];
  v_rules jsonb;
  v_gran text;
  v_bound int;
  v_half_minutes numeric;
  v_month_first date;
  v_pct int;
  v_two_from date;
begin
  select * into v_member from public.members m where m.id = p_member_id;
  select w.timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(w.booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5]),
         w.booking_rules
    into v_tz, v_open, v_rules
    from public.workspaces w where w.id = v_member.workspace_id;
  -- #446: the half-day boundary and the hours-mode equivalents, defaults like the client (WorkHours.fromRules)
  v_gran := v_rules->>'granularity';
  v_bound := coalesce((v_rules->>'half_boundary_minutes')::int, 720);
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  v_half_minutes := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;

  v_month_first := to_date(p_period || '-01', 'YYYY-MM-DD');
  -- #5246: the month runs from local midnight on its first day to local midnight on the next month's first day
  period_start := v_month_first::timestamp at time zone v_tz;
  period_end := (v_month_first + make_interval(months => 1)) at time zone v_tz;

  -- #3858: the share of the period; the included half-days of its open days
  v_pct := public.member_pct_in(v_member.id, v_month_first, coalesce(v_member.subscription_pct, 100));
  select count(*)::int into open_days
    from generate_series(v_month_first,
                         (v_month_first + make_interval(months => 1, days => -1))::date,
                         make_interval(days => 1)) d
   where extract(isodow from d)::int = any(v_open)
     and not exists (select 1 from public.closure_days c
                      where c.workspace_id = v_member.workspace_id and c.day = d::date);
  included_units := ceil(open_days * 2 * v_pct / 100.0)::int;
  -- #3858: the terms frozen by the period's invoice, else nothing while paused
  if public.member_period_invoiced(v_member.id, v_month_first) then
    if (public.member_frozen_terms(v_member.id, v_month_first)).id is not null then
      included_units := (public.member_frozen_terms(v_member.id, v_month_first)).included_half_days;
    end if;
  elsif public.member_paused_on(v_member.id, v_month_first, v_member.status) then
    included_units := 0;
  end if;

  select coalesce(sum(qe.half_days), 0)::int into extended_units
    from public.quota_extensions qe
   where qe.member_id = p_member_id and qe.period = p_period;

  if v_gran = 'hours' then
    -- #446: booked time per day in half-day equivalents: one per started half_day_hours block, at most two a day
    select coalesce(sum(least(2, greatest(1, ceil(d.day_minutes / v_half_minutes)::int))), 0)::int
      into used_units
      from (
        select date_trunc('day', r.starts_at at time zone v_tz)::date as day,
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0) as day_minutes
          from public.reservations r
         where r.member_id = p_member_id
           and r.status in ('reserved','checked_in','completed')
           and r.starts_at >= period_start and r.starts_at < period_end
           -- #624: outside-only bookings may be free or exempt
           and public.reservation_counts_for_usage(r, v_rules, v_tz)
           and public.reservation_uses_seat_quota(r)
         group by 1
      ) d;
  else
    -- each day by the time booked on it, in the month the day lies in
    select w.whole_day_counts_two_from into v_two_from from public.workspaces w where w.id = v_member.workspace_id;
    select coalesce(sum(u.units), 0)::int
      into used_units
      from (
        select public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
          from public.reservations r
          cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
         where r.member_id = p_member_id
           and r.status in ('reserved','checked_in','completed')
           and r.starts_at < period_end and r.ends_at > period_start
           and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
           -- outside-only bookings may be free or exempt
           and public.reservation_counts_for_usage(r, v_rules, v_tz)
           and public.reservation_uses_seat_quota(r)
         group by d.day) u;
  end if;
end;
$function$
