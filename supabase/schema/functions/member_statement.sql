-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.member_statement(p_member_id uuid, p_period text)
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
                 coalesce(public.vat_rate_percent_at(case when (select public.workspace_charges_vat(v_member.workspace_id)) then a.vat_rate_id end, v_tax_point),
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
                 coalesce(public.vat_rate_percent_at(case when (select public.workspace_charges_vat(v_member.workspace_id)) then a.vat_rate_id end, v_tax_point),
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
    and not exists (select 1 from public.ledger_charge_moves cm where cm.charge_id = le.id)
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
$function$
