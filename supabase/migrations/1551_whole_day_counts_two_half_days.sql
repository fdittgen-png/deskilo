-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- A day is counted by the time booked on it. Over all bookings of a person that count, a day uses two half-days when
-- bookings begin in both halves, or when the time booked reaches from one half into the other and is longer than the
-- longer half of the working day; otherwise one. A day counted the halves its bookings begin in only, so 08:30 to 17:30
-- used one: a pass of ten half-days gave ten whole days. The plan, the passes, what is billed beyond the plan and what a
-- place or an accessory costs for each half-day read that one rule (day_half_days). By the hour nothing changes.
-- The rule holds from a day on, kept for each business: for one that exists, the first day of the month after this
-- update, so no bill and no pass of a month before it changes; for one made later, from its beginning.

-- ── the first day of the rule ───────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers
alter table public.workspaces add column whole_day_counts_two_from date not null default date '2000-01-01';
comment on column public.workspaces.whole_day_counts_two_from is
  'The first day that is counted by the time booked on it, so that a whole day uses two half-days; always the first of a month, so a month has one rule. Kept by a trigger: nobody changes it.';
-- BEGIN UPGRADE 1551_whole_day_counts_two_half_days.sql
-- a month has one rule: the one that runs keeps the old, the next one begins with the new
update public.workspaces w
   set whole_day_counts_two_from =
       (date_trunc('month', public.business_now(w.id) at time zone coalesce(nullif(w.timezone, ''), 'UTC'))
        + make_interval(months => 1))::date;
-- END UPGRADE

create function public.workspaces_keep_whole_day_rule()
returns trigger language plpgsql set search_path to 'public'
as $function$
begin
  -- a value somebody writes is never taken over: a new business has the rule from its beginning, another keeps its day
  new.whole_day_counts_two_from := case when tg_op = 'UPDATE' then old.whole_day_counts_two_from else date '2000-01-01' end;
  return new;
end;
$function$;
revoke execute on function public.workspaces_keep_whole_day_rule() from public, anon, authenticated;
comment on function public.workspaces_keep_whole_day_rule() is
  'Keeps the first day that is counted by the time booked on it: a bill or a pass of a month before it would change with it.';
create trigger workspaces_keep_whole_day_rule before insert or update on public.workspaces
  for each row execute function public.workspaces_keep_whole_day_rule();

-- What a template does with the new column: nothing, it belongs to the history of one business.
-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.whole_day_counts_two_from', '{"entity":"workspace","type":"date","portability":"never","absent":"inherit","reason":"the first day that is counted by the time booked on it: kept by the server, never a setting","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── the rule ────────────────────────────────────────────────────────────────────────────────────────────────────────
-- Both without a search_path of their own on purpose: the planner takes the first into the query that asks, and the
-- second runs once for each day of each person, where setting a path costs more than the rule. They name nothing but
-- functions of the system.
create function public.booking_days(p_from timestamptz, p_to timestamptz, p_tz text, p_two_from date)
returns table (day date, begins numeric, ends numeric) language sql immutable
as $function$
  -- minutes of the clock on the wall: a day of 23 or 25 hours is a day like the others
  select b.s::date + n,
         case when n = 0 then extract(epoch from b.s::time) / 60 else 0 end,
         case when b.s::date + n = b.e::date then extract(epoch from b.e::time) / 60 else 1440 end
    from (select p_from at time zone p_tz as s, p_to at time zone p_tz as e) b
    cross join lateral generate_series(0, greatest(0, b.e::date - b.s::date - (b.e::time = time '00:00')::int)) n
   -- a booking until midnight does not touch the next day; before the first day of the rule one counts on the day it begins only
   where n = 0 or b.s::date + n >= p_two_from
$function$;
revoke execute on function public.booking_days(timestamptz, timestamptz, text, date) from public, anon, authenticated;
comment on function public.booking_days(timestamptz, timestamptz, text, date) is
  'A booking cut to its days on the clock of the business: for each day the minutes after midnight at which its part begins and ends.';

create function public.day_half_days(p_day date, p_two_from date, p_rules jsonb, p_first_begin numeric, p_last_begin numeric, p_last_end numeric, p_booked numeric)
returns integer language plpgsql immutable
as $function$
declare
  v_opens int := coalesce((p_rules->>'work_start_minutes')::int, 480);
  v_bound int := coalesce((p_rules->>'half_boundary_minutes')::int, 720);
  v_closes int := coalesce((p_rules->>'work_end_minutes')::int, 1020);
begin
  -- working hours that contradict each other are the usual ones, as where a booking is checked
  if not (v_opens >= 0 and v_opens < v_bound and v_bound < v_closes and v_closes <= 1440) then
    if p_day >= p_two_from or v_bound <= 0 or v_bound >= 1440 then
      v_bound := 720;
    end if;
    v_opens := 480;
    v_closes := 1020;
  end if;
  if p_first_begin >= v_bound then return 1; end if;
  if p_last_begin >= v_bound then return 2; end if;
  -- everything begins in the morning: from the first day of the rule on, the time booked decides; two places at the
  -- same time are no more time than one, and an hour in the morning and one at noon are no day
  if p_day >= p_two_from and p_last_end > v_bound
     and least(p_booked, p_last_end - p_first_begin) > greatest(v_bound - v_opens, v_closes - v_bound) then
    return 2;
  end if;
  return 1;
end;
$function$;
revoke execute on function public.day_half_days(date, date, jsonb, numeric, numeric, numeric, numeric) from public, anon, authenticated;
comment on function public.day_half_days(date, date, jsonb, numeric, numeric, numeric, numeric) is
  'The half-days a day uses, from all its bookings that count, each cut to the day (booking_days): the first and the last begin, the last end and the minutes booked. Two when bookings begin in both halves, or when they reach from one into the other and both the minutes booked and the time from the first begin to the last end are longer than the longer half; otherwise one.';

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;

-- ── one month of one person ─────────────────────────────────────────────────────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.member_month_units(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  v_pct int;
begin$a$, $a$  v_pct int;
  v_two_from date;
begin$a$);
  v_def := pg_temp.anchor_replace(v_def, $a$    -- the half-day slots: a day's morning and afternoon, split at the half-day boundary
    select count(distinct (date_trunc('day', r.starts_at at time zone v_tz)::date, s.slot))::int
      into used_units
      from public.reservations r
      cross join lateral (
        select case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                    + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
               then 0 else 1 end as slot
      ) s
     where r.member_id = p_member_id
       and r.status in ('reserved','checked_in','completed')
       and r.starts_at >= period_start and r.starts_at < period_end
       -- #624: outside-only bookings may be free or exempt
       and public.reservation_counts_for_usage(r, v_rules, v_tz)
       and public.reservation_uses_seat_quota(r);
$a$, $a$    -- each day by the time booked on it, in the month the day lies in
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
$a$);
  if v_def is null then
    raise exception 'member_month_units: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end
$patch$;

-- ── many months of many people ──────────────────────────────────────────────────────────────────────────────────────
-- restates 0791: 15 of 110 lines change
create or replace function public.member_months_extra_half_days(p_workspace_id uuid, p_members uuid[], p_periods text[])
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
$function$;
revoke execute on function public.member_months_extra_half_days(uuid, uuid[], text[]) from public, anon, authenticated;

-- ── the statement: what a place or an accessory costs for each half-day follows the same halves ──────────────────────
-- restates 1213: 32 of 370 lines change
create or replace function public.member_statement(p_member_id uuid, p_period text)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_caller_is_admin boolean;
  v_band public.fee_bands;
  v_tz text;
  v_open int[];
  v_period_start timestamptz;
  v_period_end timestamptz;
  v_month_first date;
  v_open_days int;
  v_pct int;
  v_included int;
  v_used int;
  v_base int := 0;
  v_overage int := 0;
  v_overage_rate int := 0;
  v_negotiated jsonb := '{}'::jsonb;
  v_discount numeric := 0;
  v_credits int;
  v_extra_half_days int := 0;
  v_supp_on boolean := false;
  v_supp_since timestamptz;
  v_supplement int := 0;
  -- #542: the same supplement broken down by VAT percent — accessories
  -- may carry different rates, and the invoice must tax each slice at
  -- its own rate.
  v_supp_by_rate jsonb := '[]'::jsonb;
  v_acc_default numeric;
  v_tax_point date;
  v_granted int := 0;
  v_cap int := 0;
  v_remaining int := 0;
  v_level_supplement int := 0;
  v_office_supplement int := 0;
  -- #desk (0059)
  v_desk_supplement int := 0;
  -- #446 working hours
  v_rules jsonb;
  v_gran text;
  v_half_minutes numeric;
  -- the first day that is counted by the time booked on it
  v_two_from date;
  -- #1154 — the month's counting reservations, fetched once.
  v_month public.reservations[];
begin
  select * into v_member from public.members where id = p_member_id;
  if v_member.id is null then raise exception 'unknown member' using errcode = 'DKN01'; end if;
  v_caller_is_admin := public.is_admin_of(v_member.workspace_id);
  if not public.may_view_member_finances(p_member_id) then
    raise exception 'not your statement' using errcode = 'DKN01';
  end if;

  select timezone,
         coalesce((select array_agg(x::int)
                     from jsonb_array_elements_text(booking_rules->'open_weekdays') x),
                  array[1,2,3,4,5]),
         public.feature_effective_in(feature_flags, 'accessorySupplements'),
         accessory_supplements_since,
         booking_rules, whole_day_counts_two_from
    into v_tz, v_open, v_supp_on, v_supp_since, v_rules, v_two_from
    from public.workspaces where id = v_member.workspace_id;
  -- #446: the half-day boundary and the hours-mode billing equivalents
  -- come from booking_rules; inconsistent values fall back to the
  -- defaults exactly like the client (WorkHours.fromRules).
  v_gran := v_rules->>'granularity';
  v_half_minutes := greatest(1, coalesce((v_rules->>'half_day_hours')::int, 4)) * 60.0;
  v_month_first := to_date(p_period || '-01', 'YYYY-MM-DD');

  -- #512 — a month fully before the membership begins owes NOTHING:
  -- no subscription, no entitlement. The workspace started when it
  -- started; earlier months must not read outstanding.
  if p_period < to_char(v_member.joined_at at time zone v_tz, 'YYYY-MM') then
    return jsonb_build_object(
      'period', p_period,
      'subscription_pct', coalesce(v_member.subscription_pct, 100),
      'fee_cents', 0, 'included_half_days', 0, 'open_days', 0,
      'used_half_days', 0, 'extra_half_days', 0, 'overage_cents', 0,
      'accessory_supplement_cents', 0, 'level_supplement_cents', 0,
      'office_supplement_cents', 0, 'desk_supplement_cents', 0,
      'credits_cents', 0, 'balance_cents', 0,
      'overage_policy', coalesce(v_member.overage_policy, 'blocked'),
      'overage_rate_cents', 0, 'granted_half_days', 0,
      'remaining_half_days', 0
    );
  end if;

  -- #3858: the share of the period
  v_pct := public.member_pct_in(v_member.id, v_month_first, coalesce(v_member.subscription_pct, 100));
  select * into v_band from public.fee_bands
    where workspace_id = v_member.workspace_id
      and from_pct < v_pct and v_pct <= to_pct;
  if v_band.id is not null then
    v_base := v_band.fee_cents;
    v_overage_rate := v_band.overage_fee_cents;
  end if;
  -- #739 — the member's own deal, when active for this month.
  declare
    v_neg public.price_negotiations;
    v_default_fee int := v_base;
    v_default_overage int := v_overage_rate;
  begin
    v_neg := public.member_deal_in(p_member_id, v_month_first);
    -- #5248: the deal is applied only while Price negotiations is on; off, it is reported, not applied
    v_negotiated := jsonb_build_object(
      'default_fee_cents', v_default_fee,
      'default_overage_fee_cents', v_default_overage,
      'fee_cents', v_neg.fee_cents,
      'overage_fee_cents', v_neg.overage_fee_cents,
      'discount_percent', v_neg.discount_percent,
      'valid_from', v_neg.valid_from,
      'active', v_neg.id is not null,
      'applied', v_neg.id is not null and public.feature_effective(v_member.workspace_id, 'priceNegotiations'));
    if (v_negotiated ->> 'applied')::boolean then
      if v_neg.fee_cents is not null then v_base := v_neg.fee_cents; end if;
      if v_neg.overage_fee_cents is not null then v_overage_rate := v_neg.overage_fee_cents; end if;
      v_discount := coalesce(v_neg.discount_percent, 0);
    end if;
  end;

  -- #5157: the open days and the units used, included and extended (granted) of the month come from one calculation,
  -- the one the booking guard and the shortfall read
  select q.period_start, q.period_end, q.open_days, q.included_units, q.used_units, q.extended_units
    into v_period_start, v_period_end, v_open_days, v_included, v_used, v_granted
    from public.member_month_units(p_member_id, p_period) q;
  -- #3858: the fee of the period
  if public.member_period_invoiced(v_member.id, v_month_first) then
    if (public.member_frozen_terms(v_member.id, v_month_first)).id is not null then
      v_base := (public.member_frozen_terms(v_member.id, v_month_first)).fee_cents;
    end if;
  elsif public.member_paused_on(v_member.id, v_month_first, v_member.status)
        -- nobody owes a fee for a month that began after they left
        or (v_member.status not in ('active', 'paused') and public.member_gone_in_month(v_member.id, v_month_first)) then
    v_base := 0;
  end if;

  select coalesce(array_agg(r), '{}') into v_month
    from public.reservations r
   where r.member_id = p_member_id
     and r.status in ('reserved','checked_in','completed')
     -- by halves a booking belongs to the months of its days, by the hour to the one it begins in
     and r.starts_at < v_period_end
     and (r.starts_at >= v_period_start or (v_gran is distinct from 'hours' and r.ends_at > v_period_start))
     -- #624: outside-only bookings may be free or exempt
     and public.reservation_counts_for_usage(r, v_rules, v_tz);

  -- #5157: v_used is member_month_units' (above)

  v_extra_half_days := public.member_units_charged(p_member_id, p_period,
    v_used - v_included - public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end));
  v_overage := v_extra_half_days * v_overage_rate;

  -- #5157: v_granted is member_month_units' extended units (above)
  v_cap := v_included + v_granted;
  v_remaining := greatest(0, v_cap - v_used);

  if v_supp_on and v_supp_since is not null then
    -- The workspace's day, the tax point create_invoice takes for the same period: on the database's day (UTC) a
    -- workspace far from UTC priced its accessories, near midnight, at another day's rate than its invoice's.
    v_tax_point := public.workspace_vat_tax_point(v_member.workspace_id, p_period);
    v_acc_default := public.workspace_default_vat_percent(v_member.workspace_id, v_tax_point);
    if v_gran = 'hours' then
      -- #446: half-day-equivalent units per seat and day. #542: seat
      -- totals split by each accessory's VAT percent (its own active
      -- rate, else the workspace default — the services resolution).
      select coalesce(jsonb_agg(jsonb_build_object(
               'percent', pr.percent, 'cents', pr.cents)
               order by pr.percent), '[]'::jsonb),
             coalesce(sum(pr.cents), 0)
      into v_supp_by_rate, v_supplement
      from (
        select rate.percent, sum(rate.unit_cents * hd.units)::int as cents
        from (
          select r.seat_id,
                 least(2, greatest(1, ceil(
                   sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                     / v_half_minutes)::int)) as units
          from unnest(v_month) r
      where true
        and r.seat_id is not null
            and r.starts_at >= greatest(v_period_start, v_supp_since)
          group by r.seat_id,
                   date_trunc('day', r.starts_at at time zone v_tz)::date
        ) hd
        join (
          select sa.seat_id,
                 coalesce(public.vat_rate_percent_at(a.vat_rate_id, v_tax_point),
                          v_acc_default) as percent,
                 sum(a.supplement_cents)::int as unit_cents
          from public.seat_accessories sa
          join public.accessories a on a.id = sa.accessory_id
          where a.active and a.supplement_cents > 0
          group by sa.seat_id, 2
        ) rate on rate.seat_id = hd.seat_id
        group by rate.percent
      ) pr;
    else
      select coalesce(jsonb_agg(jsonb_build_object(
               'percent', pr.percent, 'cents', pr.cents)
               order by pr.percent), '[]'::jsonb),
             coalesce(sum(pr.cents), 0)
      into v_supp_by_rate, v_supplement
      from (
        select rate.percent, sum(rate.unit_cents * hd.units)::int as cents
        from (
          select r.seat_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
          from unnest(v_month) r
          cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
          where r.seat_id is not null
            and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
            and r.starts_at >= v_supp_since
          group by r.seat_id, d.day
        ) hd
        join (
          select sa.seat_id,
                 coalesce(public.vat_rate_percent_at(a.vat_rate_id, v_tax_point),
                          v_acc_default) as percent,
                 sum(a.supplement_cents)::int as unit_cents
          from public.seat_accessories sa
          join public.accessories a on a.id = sa.accessory_id
          where a.active and a.supplement_cents > 0
          group by sa.seat_id, 2
        ) rate on rate.seat_id = hd.seat_id
        group by rate.percent
      ) pr;
    end if;
  end if;

  if v_gran = 'hours' then
    select coalesce(sum(l.price_cents * hx.units), 0) into v_level_supplement
    from (
      select r.level_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.level_id is not null
        and r.starts_at >= v_period_start
      group by r.level_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.levels l on l.id = hx.level_id;
  else
    select coalesce(sum(l.price_cents * lh.units), 0) into v_level_supplement
    from (
      select r.level_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.level_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.level_id, d.day
    ) lh
    join public.levels l on l.id = lh.level_id;
  end if;

  -- #office: price × distinct half-days per reserved office.
  if v_gran = 'hours' then
    select coalesce(sum(o.price_cents * hx.units), 0) into v_office_supplement
    from (
      select r.office_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.office_id is not null
        and r.starts_at >= v_period_start
      group by r.office_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.offices o on o.id = hx.office_id;
  else
    select coalesce(sum(o.price_cents * oh.units), 0) into v_office_supplement
    from (
      select r.office_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.office_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.office_id, d.day
    ) oh
    join public.offices o on o.id = oh.office_id;
  end if;

  -- #desk: price × distinct half-days per reserved desk (0059).
  if v_gran = 'hours' then
    select coalesce(sum(d.price_cents * hx.units), 0) into v_desk_supplement
    from (
      select r.desk_id,
             least(2, greatest(1, ceil(
               sum(extract(epoch from (r.ends_at - r.starts_at)) / 60.0)
                 / v_half_minutes)::int)) as units
      from unnest(v_month) r
      where true
        and r.desk_id is not null
        and r.starts_at >= v_period_start
      group by r.desk_id,
               date_trunc('day', r.starts_at at time zone v_tz)::date
    ) hx
    join public.desks d on d.id = hx.desk_id;
  else
    select coalesce(sum(d.price_cents * dh.units), 0) into v_desk_supplement
    from (
      select r.desk_id, public.day_half_days(d.day, v_two_from, v_rules, min(d.begins), max(d.begins), max(d.ends), sum(d.ends - d.begins)) as units
      from unnest(v_month) r
      cross join lateral public.booking_days(r.starts_at, r.ends_at, v_tz, v_two_from) d
      where r.desk_id is not null
        and d.day >= v_month_first and d.day < v_month_first + make_interval(months => 1)
      group by r.desk_id, d.day
    ) dh
    join public.desks d on d.id = dh.desk_id;
  end if;

  -- #512 — a credit CONSUMED by an invoice match settled that invoice;
  -- it must not ALSO improve its declared month's balance. Charges and
  -- unconsumed credits stay.
  select coalesce(sum(case when kind = 'credit' then amount_cents - public.payment_used_cents(le.id) else -amount_cents end), 0)
  into v_credits
  from public.ledger_entries le
  where le.member_id = p_member_id and le.period = p_period
    and (le.kind <> 'credit' or le.amount_cents > public.payment_used_cents(le.id))
    and (le.kind <> 'charge' or public.ledger_charge_own_invoice(le.id) is null)
    and le.allocation_mode = 'legacy';

  if v_discount > 0 then
    -- by rate first: the invoice lines read the parts, and their sum is the supplement of the statement
    select coalesce(jsonb_agg(jsonb_build_object('percent', x.percent, 'cents', x.cents) order by x.o), '[]'::jsonb),
           coalesce(sum(x.cents), 0)
      into v_supp_by_rate, v_supplement
      from (select e.o, e.value -> 'percent' as percent,
                   round((e.value ->> 'cents')::int * (100 - v_discount) / 100)::int as cents
              from jsonb_array_elements(v_supp_by_rate) with ordinality e(value, o)) x;
    v_level_supplement := round(v_level_supplement * (100 - v_discount) / 100)::int;
    v_office_supplement := round(v_office_supplement * (100 - v_discount) / 100)::int;
    v_desk_supplement := round(v_desk_supplement * (100 - v_discount) / 100)::int;
  end if;
  return jsonb_build_object(
    'period', p_period,
    'subscription_pct', v_pct,
    'fee_cents', v_base,
    'included_half_days', v_included,
    'open_days', v_open_days,
    'used_half_days', v_used,
    'extra_half_days', v_extra_half_days,
    'overage_cents', v_overage,
    'accessory_supplement_cents', v_supplement,
    'accessory_supplement_by_rate', v_supp_by_rate,
    'level_supplement_cents', v_level_supplement,
    -- #office
    'office_supplement_cents', v_office_supplement,
    'desk_supplement_cents', v_desk_supplement,
    'credits_cents', v_credits,
    'balance_cents',
      v_credits - v_base - v_overage - v_supplement - v_level_supplement
        - v_office_supplement - v_desk_supplement,
    'discount_percent', v_discount,
    'negotiated', v_negotiated,
    'overage_policy', coalesce(v_member.overage_policy, 'blocked'),
    'overage_rate_cents', v_overage_rate,
    'granted_half_days', v_granted,
    'remaining_half_days', v_remaining
  );
end;
$function$;
revoke execute on function public.member_statement(uuid, text) from public, anon;

-- ── a booking of a month that is over ───────────────────────────────────────────────────────────────────────────────
-- A booking made for a later month stays when the month no longer fits the plan. Its owner can move or shorten it, and
-- change the others of the month: only a change that uses more than before is refused.
create function public.member_units_missing(p_member_id uuid, p_at timestamptz)
returns integer language sql stable security definer set search_path to 'public'
as $function$
  select greatest(0, q.used_units - q.included_units - q.extended_units
                     - public.member_credit_uses_in_period(p_member_id, q.period_start, q.period_end))
    from public.members m
    join public.workspaces w on w.id = m.workspace_id
    cross join lateral public.member_month_units(m.id, to_char(p_at at time zone w.timezone, 'YYYY-MM')) q
   where m.id = p_member_id
$function$;
revoke execute on function public.member_units_missing(uuid, timestamptz) from public, anon, authenticated;
comment on function public.member_units_missing(uuid, timestamptz) is
  'The half-days of the person''s month that neither the plan, an extension nor a pass covers.';
do $patch$
declare
  v_def text := pg_get_functiondef('public.update_reservation(uuid, timestamptz, timestamptz)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $a$  update public.reservations
    set starts_at = p_starts_at, ends_at = p_ends_at
    where id = p_reservation_id;
  perform public.assert_member_quota(v_res.member_id, p_starts_at);
$a$, $a$  declare
    v_missing int := public.member_units_missing(v_res.member_id, p_starts_at);
  begin
    update public.reservations
      set starts_at = p_starts_at, ends_at = p_ends_at
      where id = p_reservation_id;
    -- a month already over its plan does not hold a change that uses no more than before
    if public.member_units_missing(v_res.member_id, p_starts_at) > v_missing then
      perform public.assert_member_quota(v_res.member_id, p_starts_at);
    end if;
  end;
$a$);
  if v_def is null then
    raise exception 'update_reservation: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
  v_def := pg_get_functiondef('public.move_reservation(uuid, uuid, uuid, uuid, uuid, uuid, timestamptz, timestamptz)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def, $a$  update public.reservations
     set seat_id = p_seat_id, desk_id = p_desk_id, office_id = p_office_id, level_id = p_level_id,
         starts_at = v_starts, ends_at = v_ends
   where id = v_res.id;
  perform public.assert_member_quota(v_res.member_id, v_starts);
$a$, $a$  declare
    v_missing int := public.member_units_missing(v_res.member_id, v_starts);
  begin
    update public.reservations
       set seat_id = p_seat_id, desk_id = p_desk_id, office_id = p_office_id, level_id = p_level_id,
           starts_at = v_starts, ends_at = v_ends
     where id = v_res.id;
    -- a month already over its plan does not hold a change that uses no more than before
    if public.member_units_missing(v_res.member_id, v_starts) > v_missing then
      perform public.assert_member_quota(v_res.member_id, v_starts);
    end if;
  end;
$a$);
  if v_def is null then
    raise exception 'move_reservation: the anchor is not there exactly once' using errcode = 'DKG11';
  end if;
  execute v_def;
end
$patch$;

select public.set_deskilo_schema_version(1551);
