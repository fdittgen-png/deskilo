-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.assert_member_quota(p_member_id uuid, p_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_tz text;
  v_open int[];
  v_pct int;
  v_period text;
  v_month_first date;
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_open_days int;
  v_included int;
  v_ext int;
  v_used int;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_bound int;
  v_half_minutes numeric;
begin
  select * into v_member from public.members where id = p_member_id;
  select timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5]),
         booking_rules
    into v_tz, v_open, v_rules
    from public.workspaces where id = v_member.workspace_id;
  -- #446: boundary + hours-mode equivalents, defaults like the client.
  v_gran := v_rules->>'granularity';
  v_bound := coalesce((v_rules->>'half_boundary_minutes')::int, 720);
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
  v_half_minutes := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;

  v_period := to_char(p_at at time zone v_tz, 'YYYY-MM');
  v_month_first := to_date(v_period || '-01', 'YYYY-MM-DD');
  v_period_start := to_timestamp(v_period || '-01', 'YYYY-MM-DD') at time zone v_tz;
  v_period_end := (to_timestamp(v_period || '-01', 'YYYY-MM-DD') + interval '1 month') at time zone v_tz;

  -- #3858: the share of the period
  v_pct := public.member_pct_in(v_member.id, v_month_first, coalesce(v_member.subscription_pct, 100));
  select count(*) into v_open_days
  from generate_series(v_month_first,
                       (v_month_first + interval '1 month' - interval '1 day')::date,
                       interval '1 day') d
  where extract(isodow from d)::int = any(v_open)
    and not exists (select 1 from public.closure_days c
                     where c.workspace_id = v_member.workspace_id and c.day = d::date);
  v_included := ceil(v_open_days * 2 * v_pct / 100.0)::int;
  -- #3858: the fee and the included half-days of the period
  if public.member_period_invoiced(v_member.id, v_month_first) then
    if (public.member_frozen_terms(v_member.id, v_month_first)).id is not null then
      v_included := (public.member_frozen_terms(v_member.id, v_month_first)).included_half_days;
      null;
    end if;
  elsif public.member_paused_on(v_member.id, v_month_first, v_member.status) then
    v_included := 0;
    null;
  end if;

  select coalesce(sum(half_days), 0) into v_ext from public.quota_extensions
    where member_id = p_member_id and period = v_period;

  select count(distinct (date_trunc('day', r.starts_at at time zone v_tz)::date, s.slot))
  into v_used
  from public.reservations r
  cross join lateral (
    select case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
           then 0 else 1 end as slot
  ) s
  where r.member_id = p_member_id
    and r.status in ('reserved','checked_in','completed')
    and r.starts_at >= v_period_start and r.starts_at < v_period_end
    -- #624: outside-only bookings may be free or exempt
    and public.reservation_counts_for_usage(r, v_rules, v_tz)
    and public.reservation_uses_seat_quota(r);

  -- #446 hours granularity: same half-day-equivalent conversion as
  -- member_statement, so the cap and the bill agree.
  if v_gran = 'hours' then
    select coalesce(sum(least(2, greatest(1,
             ceil(d.day_minutes / v_half_minutes)::int))), 0)
    into v_used
    from (
      select date_trunc('day', r.starts_at at time zone v_tz)::date as day,
             sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
               as day_minutes
      from public.reservations r
      where r.member_id = p_member_id
        and r.status in ('reserved','checked_in','completed')
        and r.starts_at >= v_period_start and r.starts_at < v_period_end
        -- #624: outside-only bookings may be free or exempt
        and public.reservation_counts_for_usage(r, v_rules, v_tz)
        and public.reservation_uses_seat_quota(r)
      group by 1
    ) d;
  end if;

  if v_used > v_included + v_ext + public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end) then
    -- pay-as-you-go members may go over; the overage bills at the band rate
    if coalesce(v_member.overage_policy, 'blocked') = 'payg' then
      return;
    end if;
    -- the client pins the substring 'half-day quota' of this message
    raise exception 'half-day quota exceeded — request additional half-days' using errcode = 'DKK02';
  end if;
end;
$function$
