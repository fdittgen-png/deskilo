-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (negotiated_item_price and member_statement restated with the same signatures; the statement's answer gains
-- negotiated.applied. An app of the last release reads the statement and files charges as before; while the workspace
-- has Price negotiations off it is shown, and charged, the catalogue price.)
--
-- #5248 -- a negotiated price applies only while the workspace has Price negotiations (priceNegotiations) on:
--   1. negotiated_item_price answers null unless feature_effective(<the member's workspace>, 'priceNegotiations'), so
--      its callers (record_service_charge, record_service_charge_v1, buy_package) take the catalogue price. A deal is
--      in force from its first day on in the workspace's day (workspace_today), no longer the server's.
--   2. member_statement applies the deal's fee, overage rate and supplement discount only with the feature on. Its
--      negotiated block still says what was agreed ('active') and now says whether it is applied ('applied').
--      Restated whole from its live definition (1204's, which reads the month's units from member_month_units and
--      codes both refusals DKN01): only the deal block changes; nothing else changes.
-- Stored deals stay as they are: nothing is superseded, cancelled or deleted, and turning the feature back on applies
-- them again within their own validity. Charges, packages and invoices already filed keep their amounts; an invoiced
-- month keeps its frozen terms.

-- ── 1. the deal's item price, only while the feature is on ────────────────────
-- restates 0210
create or replace function public.negotiated_item_price(p_member_id uuid, p_kind text, p_item_id uuid)
returns integer
language sql
stable
security definer
set search_path = public
as $fn$
  select (n.items -> p_kind ->> p_item_id::text)::int
    from public.price_negotiations n
    join public.members m on m.id = n.member_id
   where n.member_id = p_member_id and n.status = 'active' and n.valid_from <= public.workspace_today(m.workspace_id)
     and public.is_member_of(m.workspace_id)
     -- #5248: a deal applies only while Price negotiations is on; off, it stays stored
     and public.feature_effective(m.workspace_id, 'priceNegotiations')
   limit 1;
$fn$;
revoke execute on function public.negotiated_item_price(uuid, text, uuid) from public, anon;

-- ── 2. the statement: the deal's fee, overage and discount only while the feature is on ──
-- restates 1204: 8 of 375 lines change
create or replace function public.member_statement(p_member_id uuid, p_period text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $fn$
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
  v_bound int;
  v_half_minutes numeric;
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
         booking_rules
    into v_tz, v_open, v_supp_on, v_supp_since, v_rules
    from public.workspaces where id = v_member.workspace_id;
  -- #446: the half-day boundary and the hours-mode billing equivalents
  -- come from booking_rules; inconsistent values fall back to the
  -- defaults exactly like the client (WorkHours.fromRules).
  v_gran := v_rules->>'granularity';
  v_bound := coalesce((v_rules->>'half_boundary_minutes')::int, 720);
  if v_bound <= 0 or v_bound >= 1440 then v_bound := 720; end if;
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
    select * into v_neg from public.price_negotiations n
     where n.member_id = p_member_id and n.status = 'active'
       and n.valid_from <= v_month_first;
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
  elsif public.member_paused_on(v_member.id, v_month_first, v_member.status) then
    v_base := 0;
  end if;

  select coalesce(array_agg(r), '{}') into v_month
    from public.reservations r
   where r.member_id = p_member_id
     and r.status in ('reserved','checked_in','completed')
     and r.starts_at >= v_period_start and r.starts_at < v_period_end
     -- #624: outside-only bookings may be free or exempt
     and public.reservation_counts_for_usage(r, v_rules, v_tz);

  -- #5157: v_used is member_month_units' (above)

  v_extra_half_days := greatest(0, v_used - v_included - public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end));
  v_overage := v_extra_half_days * v_overage_rate;

  -- #5157: v_granted is member_month_units' extended units (above)
  v_cap := v_included + v_granted;
  v_remaining := greatest(0, v_cap - v_used);

  if v_supp_on and v_supp_since is not null then
    v_tax_point := public.vat_tax_point(p_period);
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
        select rate.percent, sum(rate.unit_cents)::int as cents
        from (
          select distinct
            r.seat_id,
            date_trunc('day', r.starts_at at time zone v_tz)::date as day,
            case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                    + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
               then 0 else 1 end as slot
          from unnest(v_month) r
      where true
        and r.seat_id is not null
            and r.starts_at >= greatest(v_period_start, v_supp_since)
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
    select coalesce(sum(l.price_cents), 0) into v_level_supplement
    from (
      select distinct
        r.level_id,
        date_trunc('day', r.starts_at at time zone v_tz)::date as day,
        case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                  + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
             then 0 else 1 end as slot
      from unnest(v_month) r
      where true
        and r.level_id is not null
        and r.starts_at >= v_period_start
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
    select coalesce(sum(o.price_cents), 0) into v_office_supplement
    from (
      select distinct
        r.office_id,
        date_trunc('day', r.starts_at at time zone v_tz)::date as day,
        case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                  + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
             then 0 else 1 end as slot
      from unnest(v_month) r
      where true
        and r.office_id is not null
        and r.starts_at >= v_period_start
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
    select coalesce(sum(d.price_cents), 0) into v_desk_supplement
    from (
      select distinct
        r.desk_id,
        date_trunc('day', r.starts_at at time zone v_tz)::date as day,
        case when extract(hour from r.starts_at at time zone v_tz)::int * 60
                  + extract(minute from r.starts_at at time zone v_tz)::int < v_bound
             then 0 else 1 end as slot
      from unnest(v_month) r
      where true
        and r.desk_id is not null
        and r.starts_at >= v_period_start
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
    and le.allocation_mode = 'legacy';

  if v_discount > 0 then
    v_supplement := round(v_supplement * (100 - v_discount) / 100)::int;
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
$fn$;
revoke execute on function public.member_statement(uuid, text) from public, anon;

select public.set_deskilo_schema_version(1213);
