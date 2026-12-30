-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.enforce_booking_rules(p_workspace_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_walk_up boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  begin
    perform public.enforce_booking_rules(
      p_workspace_id, p_starts_at, p_ends_at, p_walk_up, null::uuid);
  end;
  $function$

CREATE OR REPLACE FUNCTION public.enforce_booking_rules(p_workspace_id uuid, p_starts_at timestamp with time zone, p_ends_at timestamp with time zone, p_walk_up boolean, p_seat_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare rules jsonb; horizon int; min_min int; max_min int; dur int;
        tz text; local_start timestamp; local_end timestamp;
        gran text; slot int;
        ws_start int; ws_bound int; ws_end int;
        d date; ts_start timestamp; ts_bound timestamp; ts_end timestamp;
        ts_midnight timestamp;
        v_mode text; v_touches_outside boolean; v_spontaneous boolean;
begin
  select booking_rules, timezone into rules, tz
    from public.workspaces where id = p_workspace_id;
  horizon := coalesce((rules->>'advance_horizon_days')::int, 90);
  min_min := coalesce((rules->>'min_duration_minutes')::int, 30);
  max_min := coalesce((rules->>'max_duration_minutes')::int, 1440);
  if p_starts_at > public.business_now(p_workspace_id) + make_interval(days => horizon) then
    raise exception 'beyond the advance-booking horizon of % days', horizon using errcode = 'DKK08', detail = json_build_object('days', horizon)::text;
  end if;
  dur := extract(epoch from (p_ends_at - p_starts_at))::int / 60;
  if dur < min_min then
    raise exception 'below the minimum duration of % minutes', min_min using errcode = 'DKK09', detail = json_build_object('minutes', min_min)::text;
  end if;
  if dur > max_min then
    raise exception 'above the maximum duration of % minutes', max_min using errcode = 'DKK10', detail = json_build_object('minutes', max_min)::text;
  end if;

  gran := rules->>'granularity';
  -- #2631: the resource's own slot replaces the workspace granularity.
  if p_seat_id is not null then
    select s.slot_minutes into slot from public.seats s
      where s.id = p_seat_id and s.workspace_id = p_workspace_id;
    if slot is not null then
      gran := case when slot = 1440 then 'full_day' else 'minutes_' || slot end;
    end if;
  end if;
  local_start := p_starts_at at time zone tz;
  local_end := p_ends_at at time zone tz;

  -- #446: the working day comes from booking_rules (defaults 8:00 /
  -- 12:00 / 17:00 — WorkHours.defaults on the client). An inconsistent
  -- triple falls back to the defaults exactly like the client, so the
  -- constraint and the UI always agree on the canonical windows.
  ws_start := coalesce((rules->>'work_start_minutes')::int, 480);
  ws_bound := coalesce((rules->>'half_boundary_minutes')::int, 720);
  ws_end := coalesce((rules->>'work_end_minutes')::int, 1020);
  if not (ws_start >= 0 and ws_start < ws_bound
          and ws_bound < ws_end and ws_end <= 1440) then
    ws_start := 480; ws_bound := 720; ws_end := 1020;
  end if;
  d := local_start::date;
  ts_start := d::timestamp + make_interval(mins => ws_start);
  ts_bound := d::timestamp + make_interval(mins => ws_bound);
  ts_end := d::timestamp + make_interval(mins => ws_end);
  ts_midnight := d::timestamp + interval '1 day';

  -- #637: MOVED here from create_reservation v10 (0116) — the same
  -- expression, in the chokepoint's own variable names (tz for v_tz,
  -- rules for v_rules). The booking's workspace-local DAY already
  -- ended: refused unless the owner switched allow_past_bookings on
  -- (deliberate backfill). The guard is DAY-level on purpose — booking
  -- this morning's window at 15:00 records same-day attendance and
  -- stays legal.
  if ((p_ends_at - interval '1 second') at time zone tz)::date
       < (public.business_now(p_workspace_id) at time zone tz)::date
     and coalesce(rules->>'allow_past_bookings', 'false') <> 'true' then
    raise exception 'the booking lies entirely in the past' using errcode = 'DKK11';
  end if;
  -- #637: MOVED here from create_reservation v10 (0116), likewise — a
  -- walk-up check-in means "I am here NOW", so its slot must start on
  -- the workspace-local TODAY. p_walk_up IS the p_check_in flag
  -- create_reservation passes and the p_action = 'check_in' the kiosk
  -- passes, so the wall device finally obeys it too.
  if p_walk_up
     and (p_starts_at at time zone tz)::date
         <> (public.business_now(p_workspace_id) at time zone tz)::date then
    raise exception 'a walk-up check-in must start today' using errcode = 'DKK12';
  end if;

  -- #644: a booking ENDS ON THE DAY IT STARTS. Continuing into the next
  -- day is a new booking, created then — which keeps every day's
  -- occupancy, quota and bill answerable on its own day, exactly as the
  -- half-day and full-day windows always have. ts_midnight is the start
  -- day's own end, so the evening overtime walk-up that finishes there
  -- is the day's end and not a crossing; only passing it is refused.
  -- The client pins the substring 'must end on the day it starts'.
  if local_end > ts_midnight then
    raise exception 'a booking must end on the day it starts' using errcode = 'DKK13';
  end if;

  -- #634: THE outside-hours gate — one resolution, four answers, every
  -- granularity, before the shape arms. The legacy #600 key is read
  -- (never written) as the fallback: grid_within_hours = true IS
  -- 'walkup_only'.
  v_mode := coalesce(
    rules->>'outside_hours_mode',
    case when coalesce(rules->>'grid_within_hours', 'false') = 'true'
         then 'walkup_only' else 'charged' end);
  -- "Touches outside" — the window leaves the working day at either
  -- edge, in workspace-local time. It strictly CONTAINS the 0118
  -- predicate window_outside_working_hours(local_start, local_end,
  -- ws_start, ws_end): a window with no intersection at all is before
  -- ts_start or after ts_end by definition. Enforcement uses the wider
  -- predicate (spill is refused); BILLING keeps the narrow one — see
  -- the header note on that deliberate asymmetry.
  v_touches_outside := local_start < ts_start or local_end > ts_end;
  -- #637: 'spontaneous only' means exactly that — ANY walk-up passes,
  -- at either edge of the day; only booking AHEAD is refused. 0120 read
  -- it as the evening shape alone (local_start >= ts_end and local_end
  -- <= ts_midnight), so a 06:00 walk-in was refused by a mode named for
  -- spontaneity — verified live against the hosted project. The
  -- granularity shape arms below still govern what a walk-up window may
  -- look like (half-day walk-ups end at a canonical edge, grid walk-ups
  -- end on the grid), so this opens no arbitrary-window hole.
  v_spontaneous := p_walk_up;
  -- The client pins the substring 'outside the opening hours' in BOTH
  -- messages (bookingErrorText); the walkup_only one additionally says
  -- that a spontaneous check-in is still possible.
  if v_mode = 'off' and v_touches_outside then
    raise exception 'bookings outside the opening hours are not allowed' using errcode = 'DKK16';
  elsif v_mode = 'walkup_only' and v_touches_outside
        and not v_spontaneous then
    raise exception 'only spontaneous check-ins are possible outside the opening hours — booking ahead is not' using errcode = 'DKK15';
  end if;

  -- Half-day granularity (#200/#201, #446, #573): the three canonical
  -- windows are the CONFIGURED working day. Walk-ups end at a canonical
  -- edge — the boundary or the end of the day — from any earlier start
  -- (#573: a 10:00 arrival checking in for the whole day is a walk-up
  -- ending at the day's end); at or after the end of the working day
  -- they may run to local midnight (overtime, the 0026 behaviour). The
  -- client pins the substring 'half-day' (BookingGranularityError).
  if gran = 'half_day' then
    if p_walk_up then
      if not (
        (local_end = ts_bound and local_start < ts_bound)
        or (local_end = ts_end and local_start < ts_end)
        or (local_start >= ts_end and local_end = ts_midnight)
      ) then
        raise exception 'walk-ups must end at the half-day boundary or the end of the working day' using errcode = 'DKK04';
      end if;
    elsif not (
      (local_start = ts_start and local_end = ts_bound)
      or (local_start = ts_bound and local_end = ts_end)
      or (local_start = ts_start and local_end = ts_end)
    ) then
      raise exception 'bookings must cover a half-day or the full working day' using errcode = 'DKK04';
    end if;

  -- Full-day granularity (0032, #446): exactly the working day. The
  -- client pins the substring 'cover the full day'.
  elsif gran = 'full_day' then
    if not (
      (local_end = ts_end and (p_walk_up or local_start = ts_start))
      or (p_walk_up and local_start >= ts_end and local_end = ts_midnight)
    ) then
      raise exception 'bookings must cover the full day (working hours)' using errcode = 'DKK05';
    end if;

  -- Minute grid (0032): unchanged. 'hours' (#446) deliberately matches
  -- no branch — free from-to times, no grid; billing converts booked
  -- time to half-day equivalents (member_statement v8).
  elsif gran in ('minutes_5','minutes_15','minutes_30','minutes_60') then
    slot := split_part(gran, '_', 2)::int;
    if not (
      extract(second from local_end) = 0
      and extract(minute from local_end)::int % slot = 0
      and (p_walk_up or (
        extract(second from local_start) = 0
        and extract(minute from local_start)::int % slot = 0))
    ) then
      raise exception 'bookings must start and end on the %-minute grid', slot using errcode = 'DKK06', detail = json_build_object('minutes', slot)::text;
    end if;
  end if;

  perform public.assert_workspace_open(p_workspace_id, p_starts_at, p_ends_at);
end;
$function$
