-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two internal functions; create_series, assert_member_quota, member_statement and update_reservation restated whole
-- from their snapshots; member_quota_shortfall, member_months_extra_half_days, rebalance_member_credits,
-- create_reservation, kiosk_act, create_series and admin_create_reservation_for patched at asserted anchors; every
-- parameter list and grant unchanged. An app of the last release books, edits and reads its statement as before. Where
-- an edit, an administrator's booking or a series seat used to get the hierarchy guard's 23P01 for a taken parent or
-- child place, it now gets DKK26, which that app already shows as the place being taken. A booking in the first hours
-- of a month's first local day now counts in that month. A series still skips a date refused for a reason of its own;
-- an error of any other kind now refuses the whole series instead of skipping the date, and its refusals carry codes
-- that app reads as before: DKN01 with the words it reads, DKK41 for an ask it never sends.)
--
-- #5157 -- one quota calculation. member_month_units answers, for a member and a month ('YYYY-MM'): the bounds of the
-- month in the workspace's time zone, its open days, the units used (half-day slots, or by the hour the half-day
-- equivalents of each day), the units included (the share of the period, the terms frozen by its invoice, a pause) and
-- the units extended (quota_extensions). The booking guard (assert_member_quota), the credit shortfall
-- (member_quota_shortfall) and the statement (member_statement) read it instead of their three copies; the set-based
-- member_months_extra_half_days, read by the price preview, keeps its one-pass form and is held to the same figures by
-- pgTAP 803. No refusal, amount or statement figure changes: DKK02 and its words, the shortfall gross of credits, the
-- statement's keys, and a granted extension still raising what the guard allows without lowering the statement's extra
-- half-days (the owner's question on the issue).
--
-- #5158 -- one place check and one refusal code. assert_place_free refuses, for a seat, a desk or an office over a period
-- (leaving out one reservation, the booking itself on an edit): a blocked seat (assert_seat_not_blocked, DKK07), a taken
-- parent (the seat's desk, the office, the level) and a taken child (a seat on the desk, a seat or a desk in the office),
-- each with DKK26 and the words the paths used before; its DETAIL names which ({"taken": "parent"} or "child"), so
-- an app words a taken parent as the hierarchy guard's refusal reads (#1908) without reading the sentence.
-- create_reservation and kiosk_act call it in place of their inline copies; create_series, admin_create_reservation_for
-- and update_reservation, which tested the blocked seat only, now refuse a taken parent or child with DKK26 before the
-- hierarchy guard (reservation_hierarchy_guard, 0325/0326) answers 23P01. The guard stays the authority and is not
-- touched; booking_place_hidden stays where it was.
--
-- #5246 -- a member's month runs from local midnight to local midnight. The copies read midnight UTC as a local time
-- (to_timestamp(...) at time zone tz), so east of UTC the first hours of the 1st counted in the month before and west
-- of UTC the last hours of the month counted in the next. member_month_units, member_months_extra_half_days and
-- rebalance_member_credits now read the month as use_catalogue_rebalance already did: the first day at local midnight.

-- ── create_series restated, its refusals coded ────────────────────────────────
-- The dev reference project's create_series no longer read as the replayed schema, so the anchored patch below
-- (#5158) did not find its text there. It is restated first, whole, from its snapshot before this migration
-- (supabase/schema/functions, pg_get_functiondef of the replayed schema, which carries 0079 and every anchored patch
-- since: 0364, 0441, 0661, 0739, 0758, 0807), with its refusals coded, named exception classes and make_interval
-- (#5247 for create_series): the permission refusal is DKN01 with its words, an unknown pattern and a place count
-- other than one are DKK41, the step is make_interval, and the loop skips only a date refused for a reason of its
-- own (DKK01, DKK02, DKK03, DKK07, DKK19, DKK26, DKK37, exclusion_violation); any other error leaves the series.
-- A seat that does not exist in the workspace, or one the member may not see (#4148), is refused before the loop
-- as an unknown seat (DKK41), so the two still read alike now that the loop no longer skips every error.
-- The place checks the anchored patch below replaces are kept as they were. The six-argument form, dropped by 0065,
-- goes too if it is still there. Parameters and grants stay as they were.
drop function if exists public.create_series(uuid, uuid, timestamptz, timestamptz, text, timestamptz);
-- restates 0079
CREATE OR REPLACE FUNCTION public.create_series(p_workspace_id uuid, p_seat_id uuid, p_first_start timestamp with time zone, p_first_end timestamp with time zone, p_pattern text, p_until timestamp with time zone, p_desk_id uuid DEFAULT NULL::uuid, p_office_id uuid DEFAULT NULL::uuid, p_level_id uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_member public.members;
  v_rules jsonb;
  v_max_days int;
  v_series_id uuid := gen_random_uuid();
  v_start timestamptz := p_first_start;
  v_end timestamptz := p_first_end;
  v_tz text;
  v_booked jsonb := '[]'::jsonb;
  v_skipped jsonb := '[]'::jsonb;
  v_step interval;
  v_dow int;
  v_office_of uuid;
  v_level_of uuid;
  v_space boolean;
  v_validated boolean := false;
  v_id uuid;
begin
  select * into v_member from public.members
    where workspace_id = p_workspace_id and user_id = auth.uid() and status = 'active';
  if v_member.id is null then raise exception 'not an active member' using errcode = 'DKK27'; end if;
  if not public.feature_effective(p_workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;
  if not public.member_has_permission(v_member.id, 'makeReservations') then
    raise exception 'not allowed to make reservations' using errcode = 'DKN01';
  end if;
  if p_pattern not in ('daily','weekdays','weekly') then
    raise exception 'unknown pattern' using errcode = 'DKK41';
  end if;
  if (case when p_seat_id is null then 0 else 1 end
      + case when p_desk_id is null then 0 else 1 end
      + case when p_office_id is null then 0 else 1 end
      + case when p_level_id is null then 0 else 1 end) <> 1 then
    raise exception 'exactly one of seat, desk, office or level required' using errcode = 'DKK41';
  end if;
  -- #4148: a seat the member may not see is answered as one that does not exist, before any day is tried
  if p_seat_id is not null and (public.booking_place_hidden(v_member.id, p_seat_id, null, null, null)
      or not exists (select 1 from public.seats s where s.id = p_seat_id and s.workspace_id = p_workspace_id)) then
    raise exception 'unknown seat' using errcode = 'DKK41';
  end if;
  v_space := p_seat_id is null;

  select booking_rules, timezone into v_rules, v_tz
    from public.workspaces where id = p_workspace_id;
  v_max_days := coalesce((v_rules->>'max_series_days')::int, 180);
  if p_until > p_first_start + make_interval(days => v_max_days) then
    raise exception 'series exceeds the maximum of % days', v_max_days using errcode = 'DKK34', detail = json_build_object('days', v_max_days)::text;
  end if;
  perform public.enforce_booking_rules(p_workspace_id, p_first_start, p_first_end, false, 
        case when public.booking_place_hidden(v_member.id, p_seat_id, null, null, null) then null else p_seat_id end);

  -- One-time whole-space gates — identical to create_reservation v7.
  if v_space then
    if not public.level_booking_enabled(p_workspace_id) then
      raise exception 'level booking is not enabled' using errcode = 'DKK23';
    end if;
    if not (v_member.can_reserve_level or v_member.is_owner
            or v_member.is_admin
                or public.member_has_permission(v_member.id, 'manageReservations')) then
      -- the client pins this substring (0050)
      raise exception 'not allowed to reserve a level' using errcode = 'DKK21';
    end if;
    if p_desk_id is not null then
      if not exists (
        select 1 from public.desks d
        where d.id = p_desk_id and d.workspace_id = p_workspace_id
          and d.bookable_as_whole
          and not public.booking_place_hidden(v_member.id, null, d.id, null, null)
      ) then
        raise exception 'desk not bookable as a whole' using errcode = 'DKK22';
      end if;
      select d.office_id into v_office_of from public.desks d where d.id = p_desk_id;
      select o.level_id into v_level_of from public.offices o where o.id = v_office_of;
    elsif p_office_id is not null then
      if not exists (
        select 1 from public.offices o
        where o.id = p_office_id and o.workspace_id = p_workspace_id
          and o.bookable_as_whole
          and not public.booking_place_hidden(v_member.id, null, null, o.id, null)
      ) then
        raise exception 'office not bookable as a whole' using errcode = 'DKK22';
      end if;
      select o.level_id into v_level_of from public.offices o where o.id = p_office_id;
    else
      if not exists (
        select 1 from public.levels l
        where l.id = p_level_id and l.workspace_id = p_workspace_id
          and l.bookable_as_whole
          and not public.booking_place_hidden(v_member.id, null, null, null, l.id)
      ) then
        raise exception 'level not bookable as a whole' using errcode = 'DKK22';
      end if;
    end if;
    v_validated := exists (
      select 1 from public.validation_policies vp
      where vp.workspace_id = p_workspace_id
        and vp.event_type = 'space_reservation');
  end if;

  v_step := case when p_pattern = 'weekly' then make_interval(days => 7) else make_interval(days => 1) end;

  while v_start <= p_until loop
    -- weekday filter recurs in workspace-local time (spec §11 DST rule)
    v_dow := extract(isodow from v_start at time zone v_tz)::int;
    if p_pattern <> 'weekdays' or v_dow between 1 and 5 then
      begin
        -- closed days raise here and land in the skipped report, exactly
        -- like conflicts
        perform public.assert_workspace_open(p_workspace_id, v_start, v_end);
        if p_seat_id is not null then
          -- blocked seats too (#161)
          perform public.assert_seat_not_blocked(p_seat_id, v_start, v_end);
        elsif p_desk_id is not null then
          -- Cross-scale conflicts, desk scale (create_reservation v7).
          if exists (
            select 1 from public.reservations r
            join public.seats s on s.id = r.seat_id
            where s.desk_id = p_desk_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a seat on this desk is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.office_id = v_office_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.level_id = v_level_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
        elsif p_office_id is not null then
          if exists (
            select 1 from public.reservations r
            join public.seats s on s.id = r.seat_id
            join public.desks d on d.id = s.desk_id
            where d.office_id = p_office_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a seat in this office is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            join public.desks d on d.id = r.desk_id
            where d.office_id = p_office_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a desk in this office is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.level_id = v_level_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
        else
          if public.level_has_conflict(p_level_id, v_start, v_end) then
            raise exception 'the level has reservations in that period' using errcode = 'DKK26';
          end if;
        end if;

        insert into public.reservations
          (workspace_id, seat_id, desk_id, office_id, level_id, member_id,
           starts_at, ends_at, status, series_id)
        values (p_workspace_id, p_seat_id, p_desk_id, p_office_id,
                p_level_id, v_member.id, v_start, v_end, 'reserved',
                v_series_id)
        returning id into v_id;
        -- beyond-quota instances are skipped, not booked
        perform public.assert_member_quota(v_member.id, v_start);
        if v_validated then
          update public.events
            set status = 'pending', type = 'space_reservation'
            where reservation_id = v_id and action = 'created';
        end if;
        v_booked := v_booked || to_jsonb(v_start);
      exception
        -- a date refused for a reason of its own is skipped: closed (DKK01), beyond the quota (DKK02), the open
        -- bookings' limit (DKK03), a blocked seat (DKK07), the member's own booking then (DKK19), the place or its
        -- parent or child taken (DKK26, the exclusion constraints and the hierarchy guard's 23P01), a class there
        -- then (DKK37); any other error is the whole series' error
        when sqlstate 'DKK01' or sqlstate 'DKK02' or sqlstate 'DKK03' or sqlstate 'DKK07' or sqlstate 'DKK19'
          or sqlstate 'DKK26' or sqlstate 'DKK37' or exclusion_violation then
        v_skipped := v_skipped || to_jsonb(v_start);
      end;
    end if;
    v_start := v_start + v_step;
    v_end := v_end + v_step;
  end loop;

  return jsonb_build_object(
    'series_id', v_series_id,
    'booked', v_booked,
    'skipped', v_skipped
  );
end;
$function$;
-- its posture as 0065 left it: members call it, nobody else
revoke execute on function public.create_series(uuid, uuid, timestamptz, timestamptz, text, timestamptz, uuid, uuid, uuid) from public, anon;
grant execute on function public.create_series(uuid, uuid, timestamptz, timestamptz, text, timestamptz, uuid, uuid, uuid) to authenticated;

-- ── #5157: the units of a member's month ─────────────────────────────────────
create or replace function public.member_month_units(
  p_member_id uuid,
  p_period text,
  out period_start timestamptz,
  out period_end timestamptz,
  out open_days int,
  out used_units int,
  out included_units int,
  out extended_units int)
language plpgsql
stable
security definer
set search_path = public
as $fn$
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
    -- the half-day slots: a day's morning and afternoon, split at the half-day boundary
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
  end if;
end;
$fn$;
revoke execute on function public.member_month_units(uuid, text, out timestamptz, out timestamptz, out int, out int,
  out int, out int) from public, anon, authenticated;

-- ── #5158: one place check ──────────────────────────────────────────────────
create or replace function public.assert_place_free(
  p_seat_id uuid,
  p_desk_id uuid,
  p_office_id uuid,
  p_starts_at timestamptz,
  p_ends_at timestamptz,
  p_except_id uuid default null)
returns void
language plpgsql
stable
security definer
set search_path = public
as $fn$
declare
  v_desk_id uuid;
  v_office_id uuid;
  v_level_id uuid;
begin
  if p_seat_id is not null then
    perform public.assert_seat_not_blocked(p_seat_id, p_starts_at, p_ends_at);
    select s.desk_id into v_desk_id from public.seats s where s.id = p_seat_id;
    -- 0059: the seat's desk reserved as a whole blocks the seat
    if exists (
      select 1 from public.reservations r
       where r.desk_id = v_desk_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'desk is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
    end if;
    select d.office_id into v_office_id from public.desks d where d.id = v_desk_id;
  elsif p_desk_id is not null then
    if exists (
      select 1 from public.reservations r
      join public.seats s on s.id = r.seat_id
       where s.desk_id = p_desk_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a seat on this desk is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    select d.office_id into v_office_id from public.desks d where d.id = p_desk_id;
  elsif p_office_id is not null then
    if exists (
      select 1 from public.reservations r
      join public.seats s on s.id = r.seat_id
      join public.desks d on d.id = s.desk_id
       where d.office_id = p_office_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a seat in this office is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    -- 0059: a desk inside reserved as a whole blocks the office too
    if exists (
      select 1 from public.reservations r
      join public.desks d on d.id = r.desk_id
       where d.office_id = p_office_id and r.id is distinct from p_except_id
         and r.status in ('reserved','checked_in')
         and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
    ) then
      raise exception 'a desk in this office is already reserved in that period' using errcode = 'DKK26',
        detail = '{"taken": "child"}';
    end if;
    v_office_id := p_office_id;
  else
    -- a level's booking (or none): level_has_conflict and the hierarchy guard answer it
    return;
  end if;
  if p_office_id is null and exists (
    select 1 from public.reservations r
     where r.office_id = v_office_id and r.id is distinct from p_except_id
       and r.status in ('reserved','checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
  ) then
    raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
  end if;
  select o.level_id into v_level_id from public.offices o where o.id = v_office_id;
  if exists (
    select 1 from public.reservations r
     where r.level_id = v_level_id and r.id is distinct from p_except_id
       and r.status in ('reserved','checked_in')
       and tstzrange(r.starts_at, r.ends_at) && tstzrange(p_starts_at, p_ends_at)
  ) then
    raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26',
        detail = '{"taken": "parent"}';
  end if;
end;
$fn$;
revoke execute on function public.assert_place_free(uuid, uuid, uuid, timestamptz, timestamptz, uuid)
  from public, anon, authenticated;

-- ── #5157: the guard, the statement and the edit, restated whole ─────────────
-- Each from its snapshot (supabase/schema/functions, pg_get_functiondef of the replayed schema, which carries every
-- anchored patch since its last whole definition), changed only where it reads member_month_units or
-- assert_place_free; the statement's two refusals now name their code (DKN01, a permission refusal: an unknown member
-- reads as one the caller may not see), their words unchanged. Their grants stay as they were.
-- restates 0118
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
  -- #5157: the units used, included and extended of the month come from one calculation (member_month_units),
  -- the one the statement reads too
  v_period := to_char(p_at at time zone (select w.timezone from public.workspaces w where w.id = v_member.workspace_id),
                      'YYYY-MM');
  select q.period_start, q.period_end, q.included_units, q.extended_units, q.used_units
    into v_period_start, v_period_end, v_included, v_ext, v_used
    from public.member_month_units(p_member_id, v_period) q;

  if v_used > v_included + v_ext + public.member_credit_uses_in_period(p_member_id, v_period_start, v_period_end) then
    -- pay-as-you-go members may go over; the overage bills at the band rate
    if coalesce(v_member.overage_policy, 'blocked') = 'payg' then
      return;
    end if;
    -- the client pins the substring 'half-day quota' of this message
    raise exception 'half-day quota exceeded — request additional half-days' using errcode = 'DKK02';
  end if;
end;
$function$;
revoke execute on function public.assert_member_quota(uuid, timestamptz) from public, anon, authenticated;

-- restates 0118: 10 of 372 lines change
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
    if v_neg.id is not null then
      if v_neg.fee_cents is not null then v_base := v_neg.fee_cents; end if;
      if v_neg.overage_fee_cents is not null then v_overage_rate := v_neg.overage_fee_cents; end if;
    end if;
    v_negotiated := jsonb_build_object(
      'default_fee_cents', v_default_fee,
      'default_overage_fee_cents', v_default_overage,
      'fee_cents', v_neg.fee_cents,
      'overage_fee_cents', v_neg.overage_fee_cents,
      'discount_percent', v_neg.discount_percent,
      'valid_from', v_neg.valid_from,
      'active', v_neg.id is not null);
    v_discount := coalesce(v_neg.discount_percent, 0);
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
$function$;
revoke execute on function public.member_statement(uuid, text) from public, anon;
grant execute on function public.member_statement(uuid, text) to authenticated;

-- restates 0113
CREATE OR REPLACE FUNCTION public.update_reservation(p_reservation_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_res public.reservations;
begin
  select r.* into v_res from public.reservations r
    join public.members m on m.id = r.member_id
    where r.id = p_reservation_id and m.user_id = auth.uid();
  if v_res.id is null then raise exception 'not your reservation' using errcode = 'DKK29'; end if;
  if (p_starts_at < v_res.starts_at or p_ends_at > v_res.ends_at)
     and not public.feature_effective(v_res.workspace_id, 'placeBooking') then
    raise exception 'place booking is off in this workspace' using errcode = '55000';
  end if;

  if v_res.status = 'checked_in' then
    if p_starts_at <> v_res.starts_at then
      raise exception 'a running booking keeps its start' using errcode = 'DKK31';
    end if;
    if p_ends_at <= now() then
      raise exception 'the new end must lie ahead' using errcode = 'DKK32';
    end if;
    -- Walk-up shape checks: the END must land on a canonical edge /
    -- the grid, the (immovable) start may sit anywhere — a running
    -- booking's start is often the anchored arrival instant.
    perform public.enforce_booking_rules(
      v_res.workspace_id, p_starts_at, p_ends_at, true, v_res.seat_id);
  elsif v_res.status = 'reserved' then
    perform public.enforce_booking_rules(
      v_res.workspace_id, p_starts_at, p_ends_at, false, v_res.seat_id);
  else
    raise exception 'only upcoming reservations can be edited' using errcode = 'DKK33';
  end if;

  -- #5158: a blocked seat, a taken parent or child place at the new times, the booking itself left out: one helper,
  -- one code (DKK07, DKK26); a level's booking is left to the hierarchy guard
  perform public.assert_place_free(v_res.seat_id, v_res.desk_id, v_res.office_id, p_starts_at, p_ends_at, v_res.id);
  update public.reservations
    set starts_at = p_starts_at, ends_at = p_ends_at
    where id = p_reservation_id;
  perform public.assert_member_quota(v_res.member_id, p_starts_at);
end;
$function$;
revoke execute on function public.update_reservation(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.update_reservation(uuid, timestamptz, timestamptz) to authenticated;

-- ── the other callers, each at asserted anchors of its body ─────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
declare
  v_pattern text;
  v_out text;
begin
  if (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then
    return replace(p_def, p_old, p_new);
  end if;
  if position(p_old in p_def) > 0 then
    return null;
  end if;
  -- the hosted body and the replay from empty may wrap lines differently: every whitespace run is whitespace
  v_pattern := regexp_replace(btrim(p_old, E' \t\n'), '([.^$*+?()\[\]{}|\\])', '\\\1', 'g');
  v_pattern := regexp_replace(v_pattern, '\s+', '\\s*', 'g');
  v_out := regexp_replace(p_def, v_pattern, replace(btrim(p_new, E' \t\n'), '\', '\\'));
  return case when v_out = p_def then null else v_out end;
end
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- #5157: the shortfall reads member_month_units
do $patch$
declare
  v_def text := pg_get_functiondef('public.member_quota_shortfall(uuid, timestamp with time zone)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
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
$o$,
    $n$
  select * into v_member from public.members where id = p_member_id;
  -- #5157: the units used, included and extended of the month come from one calculation (member_month_units),
  -- the one the statement reads too
  v_period := to_char(p_at at time zone (select w.timezone from public.workspaces w where w.id = v_member.workspace_id),
                      'YYYY-MM');
  select q.period_start, q.period_end, q.included_units, q.extended_units, q.used_units
    into v_period_start, v_period_end, v_included, v_ext, v_used
    from public.member_month_units(p_member_id, v_period) q;
$n$);
  if v_def is null then
    raise exception '#5157: anchor 1 of member_quota_shortfall is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- #5246: the price preview's one pass and the credit rebalance read the month from local midnight, like member_month_units
do $patch$
declare
  v_def text := pg_get_functiondef('public.member_months_extra_half_days(uuid, uuid[], text[])'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
           (to_timestamp(t.p || '-01', 'YYYY-MM-DD') at time zone v_tz)::timestamptz as ps,
           ((to_timestamp(t.p || '-01', 'YYYY-MM-DD') + interval '1 month') at time zone v_tz)::timestamptz as pe,
$o$,
    $n$
           -- #5246: the month from local midnight to local midnight, as member_month_units reads it
           (to_date(t.p || '-01', 'YYYY-MM-DD')::timestamp at time zone v_tz) as ps,
           ((to_date(t.p || '-01', 'YYYY-MM-DD') + make_interval(months => 1)) at time zone v_tz) as pe,
$n$);
  if v_def is null then
    raise exception '#5246: anchor 1 of member_months_extra_half_days is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.rebalance_member_credits(uuid, timestamp with time zone, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
  v_from := to_timestamp(v_period || '-01', 'YYYY-MM-DD') at time zone v_tz;
  v_to := (to_timestamp(v_period || '-01', 'YYYY-MM-DD') + interval '1 month') at time zone v_tz;
$o$,
    $n$
  -- #5246: the month from local midnight to local midnight, as member_month_units reads it
  v_from := to_date(v_period || '-01', 'YYYY-MM-DD')::timestamp at time zone v_tz;
  v_to := (to_date(v_period || '-01', 'YYYY-MM-DD') + make_interval(months => 1)) at time zone v_tz;
$n$);
  if v_def is null then
    raise exception '#5246: anchor 1 of rebalance_member_credits is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- #5158: every booking path checks the place through assert_place_free
do $patch$
declare
  v_def text := pg_get_functiondef('public.create_reservation(uuid, uuid, uuid, timestamp with time zone, timestamp with time zone, boolean, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
        if tstzrange(coalesce(v_seat.blocked_from, '-infinity'::timestamptz),
                     coalesce(v_seat.blocked_to, 'infinity'::timestamptz))
           && tstzrange(v_starts, v_ends)
           and (v_seat.blocked_from is not null or v_seat.blocked_to is not null) then
          raise exception 'seat is blocked in that period' using errcode = 'DKK07';
        end if;
        -- 0059: the seat's DESK reserved as a whole blocks the seat.
        if exists (
          select 1 from public.reservations r
          where r.desk_id = v_seat.desk_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'desk is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
        select d.office_id into v_office_id from public.desks d where d.id = v_seat.desk_id;
        if exists (
          select 1 from public.reservations r
          where r.office_id = v_office_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
        select o.level_id into v_level_id from public.offices o where o.id = v_office_id;
        if exists (
          select 1 from public.reservations r
          where r.level_id = v_level_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
$o$,
    $n$
        -- #5158: a blocked seat, its desk, office or level taken: one helper, one code (DKK07, DKK26)
        perform public.assert_place_free(v_seat.id, null, null, v_starts, v_ends);
$n$);
  if v_def is null then
    raise exception '#5158: anchor 1 of create_reservation is not where expected' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$
        if exists (
          select 1 from public.reservations r
          join public.seats s on s.id = r.seat_id
          where s.desk_id = p_desk_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'a seat on this desk is already reserved in that period' using errcode = 'DKK26';
        end if;
        select d.office_id into v_office_id from public.desks d where d.id = p_desk_id;
        if exists (
          select 1 from public.reservations r
          where r.office_id = v_office_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
        select o.level_id into v_level_id from public.offices o where o.id = v_office_id;
        if exists (
          select 1 from public.reservations r
          where r.level_id = v_level_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
$o$,
    $n$
        -- #5158: a seat on the desk, its office or level taken: one helper, one code (DKK26)
        perform public.assert_place_free(null, p_desk_id, null, v_starts, v_ends);
$n$);
  if v_def is null then
    raise exception '#5158: anchor 2 of create_reservation is not where expected' using errcode = 'P0001';
  end if;
  v_def := pg_temp.anchor_replace(v_def, $o$
        if exists (
          select 1 from public.reservations r
          join public.seats s on s.id = r.seat_id
          join public.desks d on d.id = s.desk_id
          where d.office_id = p_office_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'a seat in this office is already reserved in that period' using errcode = 'DKK26';
        end if;
        -- 0059: a desk inside reserved as a whole blocks the office too.
        if exists (
          select 1 from public.reservations r
          join public.desks d on d.id = r.desk_id
          where d.office_id = p_office_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'a desk in this office is already reserved in that period' using errcode = 'DKK26';
        end if;
        select o.level_id into v_level_id from public.offices o where o.id = p_office_id;
        if exists (
          select 1 from public.reservations r
          where r.level_id = v_level_id
            and r.status in ('reserved','checked_in')
            and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
        ) then
          raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
        end if;
$o$,
    $n$
        -- #5158: a seat or a desk in the office, its level taken: one helper, one code (DKK26)
        perform public.assert_place_free(null, null, p_office_id, v_starts, v_ends);
$n$);
  if v_def is null then
    raise exception '#5158: anchor 3 of create_reservation is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.kiosk_act(uuid, text, text, uuid, timestamp with time zone, timestamp with time zone, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
      if tstzrange(coalesce(v_seat.blocked_from, '-infinity'::timestamptz),
                   coalesce(v_seat.blocked_to, 'infinity'::timestamptz))
         && tstzrange(v_starts, v_ends)
         and (v_seat.blocked_from is not null or v_seat.blocked_to is not null) then
        raise exception 'seat is blocked in that period' using errcode = 'DKK07';
      end if;
      -- 0059: the seat's DESK reserved as a whole blocks the walk-up too.
      if exists (
        select 1 from public.reservations r
        where r.desk_id = v_seat.desk_id
          and r.status in ('reserved','checked_in')
          and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
      ) then
        raise exception 'desk is reserved as a whole in that period' using errcode = 'DKK26';
      end if;
      select d.office_id into v_office_id from public.desks d where d.id = v_seat.desk_id;
      if exists (
        select 1 from public.reservations r
        where r.office_id = v_office_id
          and r.status in ('reserved','checked_in')
          and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
      ) then
        raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26';
      end if;
      if exists (
        select 1 from public.reservations r
        where r.level_id = (select o.level_id from public.offices o where o.id = v_office_id)
          and r.status in ('reserved','checked_in')
          and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_starts, v_ends)
      ) then
        raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
      end if;
$o$,
    $n$
      -- #5158: a blocked seat, its desk, office or level taken: one helper, one code (DKK07, DKK26)
      perform public.assert_place_free(v_seat.id, null, null, v_starts, v_ends);
$n$);
  if v_def is null then
    raise exception '#5158: anchor 1 of kiosk_act is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.create_series(uuid, uuid, timestamp with time zone, timestamp with time zone, text, timestamp with time zone, uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
        if p_seat_id is not null then
          -- blocked seats too (#161)
          perform public.assert_seat_not_blocked(p_seat_id, v_start, v_end);
        elsif p_desk_id is not null then
          -- Cross-scale conflicts, desk scale (create_reservation v7).
          if exists (
            select 1 from public.reservations r
            join public.seats s on s.id = r.seat_id
            where s.desk_id = p_desk_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a seat on this desk is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.office_id = v_office_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'office is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.level_id = v_level_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
        elsif p_office_id is not null then
          if exists (
            select 1 from public.reservations r
            join public.seats s on s.id = r.seat_id
            join public.desks d on d.id = s.desk_id
            where d.office_id = p_office_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a seat in this office is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            join public.desks d on d.id = r.desk_id
            where d.office_id = p_office_id
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'a desk in this office is already reserved in that period' using errcode = 'DKK26';
          end if;
          if exists (
            select 1 from public.reservations r
            where r.level_id = v_level_of
              and r.status in ('reserved','checked_in')
              and tstzrange(r.starts_at, r.ends_at) && tstzrange(v_start, v_end)
          ) then
            raise exception 'level is reserved as a whole in that period' using errcode = 'DKK26';
          end if;
        else
          if public.level_has_conflict(p_level_id, v_start, v_end) then
            raise exception 'the level has reservations in that period' using errcode = 'DKK26';
          end if;
        end if;
$o$,
    $n$
        if p_level_id is not null then
          if public.level_has_conflict(p_level_id, v_start, v_end) then
            raise exception 'the level has reservations in that period' using errcode = 'DKK26';
          end if;
        else
          -- #5158: a blocked seat, a taken parent or child place: one helper, one code (DKK07, DKK26)
          perform public.assert_place_free(p_seat_id, p_desk_id, p_office_id, v_start, v_end);
        end if;
$n$);
  if v_def is null then
    raise exception '#5158: anchor 1 of create_series is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.admin_create_reservation_for(uuid, uuid, uuid, timestamp with time zone, timestamp with time zone, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$
    perform public.assert_seat_not_blocked(p_seat_id, p_starts_at, p_ends_at);
$o$,
    $n$
    -- #5158: a blocked seat, its desk, office or level taken: one helper, one code (DKK07, DKK26)
    perform public.assert_place_free(p_seat_id, null, null, p_starts_at, p_ends_at);
$n$);
  if v_def is null then
    raise exception '#5158: anchor 1 of admin_create_reservation_for is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1204);
