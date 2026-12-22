-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (five functions no client may call; four functions restated with the same parameters, results and refusals; nothing
--  stored changes. An app of the last release books, schedules and reassigns as before.)
--
-- Five questions about a session get one answer each. Until now the open hours were computed in two places and "the
-- practitioner is taken" was written in three, so every new rule had to be added to each copy.
--   * session_practitioner_open: when a practitioner is open on a day, their hours less the time they are away.
--   * session_practitioner_away: when they are away. Nothing records that yet, so the answer is empty.
--   * session_practitioner_taken: whether another session holds them over a time.
--   * session_room_taken: whether a session, or a booking of the room's place, holds a room over a time.
--   * session_given_by: who gives a session, and under which engagement.
-- The free times, the working-hours test, the reassignment and the rules of a session now ask these. The exclusion
-- constraints sessions_practitioner_free and sessions_room_free stay as they are: two writers at the same moment are
-- decided by them, the functions only answer before that.

-- ── when a practitioner is away ───────────────────────────────────────────────────────────────────────────────────────
-- The parts of [span] in which this practitioner is not available although their hours say so. Empty today; an absence or
-- work elsewhere is added here and nowhere else, and the open hours below follow.
create or replace function public.session_practitioner_away(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select '{}'::tstzmultirange
$fn$;
revoke execute on function public.session_practitioner_away(uuid, uuid, tstzrange) from public, anon, authenticated;

-- ── when a practitioner is open ───────────────────────────────────────────────────────────────────────────────────────
-- The open time of a practitioner on [day], a calendar day of the business: the weekly hours and the dated ones, less what
-- is marked as not available and less the time away. A closure day has none. Hours are wall-clock times: on the day the
-- clocks change they are read on the business's clock, so the same hours last an hour less or more. What is already booked
-- is not taken out: that is session_practitioner_taken. Call it once per practitioner and day, not per start time.
create or replace function public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date)
returns tstzmultirange language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
  v_open tstzmultirange := '{}';
  v_shut tstzmultirange := '{}';
  v_from timestamptz;
  v_to timestamptz;
  h record;
begin
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return '{}';
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  -- the weekly pattern and the dated exceptions; what is not available is taken out of what is
  for h in
    select x.starts, x.ends, x.available from public.session_practitioner_hours x
     where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
       and (x.on_date = p_day or x.weekday = extract(isodow from p_day)::int)
  loop
    v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
    v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
    -- on the day the clocks go forward, hours that lie inside the skipped hour come out empty or reversed
    if v_from < v_to then
      if h.available then
        v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      else
        v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      end if;
    end if;
  end loop;
  v_open := v_open - v_shut;
  if isempty(v_open) then
    return v_open;
  end if;
  -- the time away is asked once, from the first opening of the day to its last closing
  return v_open - public.session_practitioner_away(p_workspace_id, p_practitioner_id, range_merge(v_open));
end;
$fn$;
revoke execute on function public.session_practitioner_open(uuid, uuid, date) from public, anon, authenticated;

-- ── whether a practitioner is taken ───────────────────────────────────────────────────────────────────────────────────
-- Whether a session this practitioner gives meets [span]. A session counts with its buffers, and only in a state that
-- occupies its time. Two that touch end to start do not meet. [except] is the session being written or moved, which never
-- stands in its own way; null leaves out none.
create or replace function public.session_practitioner_taken(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange,
                                                             p_except uuid default null)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
begin
  return exists (select 1 from public.sessions o
                  where o.workspace_id = p_workspace_id and o.practitioner_id = p_practitioner_id
                    and o.id is distinct from p_except
                    and public.session_state_occupies(o.state) and o.occupied && p_span);
end;
$fn$;
revoke execute on function public.session_practitioner_taken(uuid, uuid, tstzrange, uuid) from public, anon, authenticated;

-- ── whether a room is taken ───────────────────────────────────────────────────────────────────────────────────────────
-- Whether [room] is held over [span], by a session in it (buffers included, [except] left out) or, for a room members can
-- also book as a place, by a booking of that place or of one above or below it. It reads every booking, also those the
-- person asking may not see, and answers only yes or no.
create or replace function public.session_room_taken(p_workspace_id uuid, p_room_id uuid, p_span tstzrange,
                                                     p_except uuid default null)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
begin
  if exists (select 1 from public.sessions o
              where o.workspace_id = p_workspace_id and o.room_id = p_room_id
                and o.id is distinct from p_except
                and public.session_state_occupies(o.state) and o.occupied && p_span) then
    return true;
  end if;
  -- a shared room: a booking of its place, or of a place above or below it, takes it too
  return exists (select 1 from public.session_rooms r
                   join public.reservations b on b.workspace_id = r.workspace_id
                  where r.workspace_id = p_workspace_id and r.id = p_room_id and r.place_id is not null
                    and b.status in ('reserved', 'checked_in')
                    and tstzrange(b.starts_at, b.ends_at) && p_span
                    and public.places_meet(
                          case when b.seat_id is not null then 'seat'
                               when b.desk_id is not null then 'desk'
                               when b.office_id is not null then 'office' else 'level' end,
                          coalesce(b.seat_id, b.desk_id, b.office_id, b.level_id),
                          r.place_kind, r.place_id));
end;
$fn$;
revoke execute on function public.session_room_taken(uuid, uuid, tstzrange, uuid) from public, anon, authenticated;

-- ── who gives a session ───────────────────────────────────────────────────────────────────────────────────────────────
-- The people who give a session, in order, each with their role and the engagement they give it under (null while none is
-- chosen). One row today: the session's practitioner, as its teacher. No row for a session that does not exist.
create or replace function public.session_given_by(p_session_id uuid)
returns table (practitioner_id uuid, engagement_id uuid, role text, "position" int)
language sql stable security definer set search_path = public as $fn$
  select s.practitioner_id, s.engagement_id, 'teacher'::text, 0
    from public.sessions s
   where s.id = p_session_id
$fn$;
revoke execute on function public.session_given_by(uuid) from public, anon, authenticated;

-- ── the free times ────────────────────────────────────────────────────────────────────────────────────────────────────
-- The free times of [service] on [day] (the business's calendar day), for [practitioner] or, null, every practitioner who
-- gives it; [rank] is the practitioner's place in the fixed order. Read by the free times a person sees and by the booking.
-- restates 1182
create or replace function public.session_free_times_core(p_workspace_id uuid, p_service_id uuid, p_practitioner_id uuid,
                                                          p_day date)
returns table (practitioner_id uuid, starts_at timestamptz, ends_at timestamptz, rank int)
language plpgsql stable security definer set search_path = public as $fn$
declare
  v_t record;
  v_service public.services;
  v_zone text;
  v_rules jsonb;
  v_earliest timestamptz;
  v_latest timestamptz;
  v_rank int := 0;
  p record;
  v_open tstzmultirange;
  v_span tstzrange;
  v_wall timestamp;
  w record;
  v_end timestamptz;
  v_occ tstzrange;
begin
  select * into v_t from public.session_appointment_times(p_workspace_id, p_service_id);
  if v_t.duration_minutes is null or p_day is null then
    return;
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = p_workspace_id;
  v_rules := public.session_booking_rules(p_workspace_id, p_service_id);
  v_earliest := now() + make_interval(mins => (v_rules ->> 'closes_minutes')::int);
  v_latest := now() + make_interval(days => (v_rules ->> 'opens_days')::int);
  for p in
    select sp.id
      from public.session_practitioners sp
      join public.session_practitioner_services ps on ps.practitioner_id = sp.id and ps.service_id = p_service_id
     where sp.workspace_id = p_workspace_id and sp.retired_at is null
       and (p_practitioner_id is null or sp.id = p_practitioner_id)
     order by lower(sp.display_name), sp.id
  loop
    v_rank := v_rank + 1;
    -- read once for the day, never per start time
    v_open := public.session_practitioner_open(p_workspace_id, p.id, p_day);
    for v_span in select u from unnest(v_open) u order by lower(u) loop
      -- on the step from the span's start, in wall time: a skipped wall time is not offered, a repeated one once
      v_wall := lower(v_span) at time zone v_zone;
      loop
        select * into w from public.session_wall_instant(v_wall::date, v_wall::time, v_zone, 'earlier');
        v_end := w.instant + make_interval(mins => v_t.duration_minutes);
        exit when v_end > upper(v_span) or v_wall::date > p_day;
        if w.note is distinct from 'gap' and w.instant >= lower(v_span)
           and w.instant >= v_earliest and w.instant <= v_latest then
          v_occ := tstzrange(w.instant - make_interval(mins => v_t.buffer_before),
                             v_end + make_interval(mins => v_t.buffer_after), '[)');
          if not public.session_practitioner_taken(p_workspace_id, p.id, v_occ)
             and (coalesce(v_service.delivery, 'on_site') = 'online'
                  or exists (select 1 from public.session_rooms r
                              where r.workspace_id = p_workspace_id and r.retired_at is null
                                and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))
                                and not public.session_room_taken(p_workspace_id, r.id, v_occ))) then
            practitioner_id := p.id;
            starts_at := w.instant;
            ends_at := v_end;
            rank := v_rank;
            return next;
          end if;
        end if;
        v_wall := v_wall + make_interval(mins => v_t.step);
      end loop;
    end loop;
  end loop;
end;
$fn$;
revoke execute on function public.session_free_times_core(uuid, uuid, uuid, date) from public, anon, authenticated;

-- ── whether a practitioner works at a time ────────────────────────────────────────────────────────────────────────────
-- Whether [from, to) lies whole in the open time of the day [from] falls on. Whether the practitioner is free then is
-- session_practitioner_taken, not this.
-- restates 1252
create or replace function public.session_practitioner_works(p_workspace_id uuid, p_practitioner_id uuid,
                                                             p_from timestamptz, p_to timestamptz)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if v_zone is null or p_from is null or p_to is null or p_from >= p_to then
    return false;
  end if;
  return public.session_practitioner_open(p_workspace_id, p_practitioner_id, (p_from at time zone v_zone)::date)
         @> tstzrange(p_from, p_to, '[)');
end;
$fn$;
revoke execute on function public.session_practitioner_works(uuid, uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

-- ── the desk's reassignment ───────────────────────────────────────────────────────────────────────────────────────────
-- restates 1252: 1 of 86 lines change
create or replace function public.appointment_reassign_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
                                                          p_practitioner_id uuid, p_room_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_s public.sessions;
  v_b public.session_bookings;
  v_service public.services;
  v_room uuid;
  v_constraint text;
  v_detail text;
begin
  -- the right first, before any replay: a person who lost it learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  if not public.session_books_for_anyone(p_workspace_id) then
    if public.has_permission(p_workspace_id, 'bookOwnAppointments') then
      perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
    end if;
    perform public.refuse('DKN01', null, 'reassigning an appointment is not allowed');
  end if;
  if p_request_id is null or p_session_id is null or p_practitioner_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'a reassignment names its appointment and whom');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'reassign',
    md5(concat_ws('|', auth.uid(), p_session_id, p_practitioner_id, coalesce(p_room_id::text, 'kept'))));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held')
   order by b.created_datetime limit 1 for update;
  if v_s.id is null or v_s.origin <> 'appointment' or v_s.state not in ('scheduled', 'held_for_payment')
     or v_s.starts_at <= now() or v_b.id is null then
    perform public.refuse('DKO08', '{"reason": "not_movable"}'::jsonb, 'only an appointment still to come is reassigned');
  end if;
  select * into v_service from public.services s where s.workspace_id = p_workspace_id and s.id = v_s.service_id;
  if not exists (select 1 from public.session_practitioners sp
                   join public.session_practitioner_services ps on ps.practitioner_id = sp.id
                  where sp.workspace_id = p_workspace_id and sp.id = p_practitioner_id and sp.retired_at is null
                    and ps.service_id = v_s.service_id) then
    perform public.refuse('DKO08', '{"reason": "not_delivered"}'::jsonb, 'this practitioner does not give this service');
  end if;
  -- the room named is one of the service's kind still in use; none named keeps the room the appointment has
  v_room := coalesce(p_room_id, v_s.room_id);
  if p_room_id is not null and not exists (
       select 1 from public.session_rooms r
        where r.workspace_id = p_workspace_id and r.id = p_room_id and r.retired_at is null
          and coalesce(v_service.delivery, 'on_site') <> 'online'
          and (v_service.room_kind is null or lower(btrim(r.kind)) = lower(btrim(v_service.room_kind)))) then
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'this room does not take this service');
  end if;
  -- the new practitioner works then and holds nothing else over the time, buffers included; the next free time is
  -- theirs alone, so the desk can offer it
  if not public.session_practitioner_works(p_workspace_id, p_practitioner_id, v_s.starts_at, v_s.ends_at)
     or public.session_practitioner_taken(p_workspace_id, p_practitioner_id, v_s.occupied, v_s.id) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
      'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
      'this practitioner is not free then');
  end if;
  -- one statement: the old practitioner (and room) are released only as the new ones are taken. A room is written
  -- only when it changes, so the shared-room guard reads only a room the appointment did not hold already.
  begin
    if v_room is distinct from v_s.room_id then
      update public.sessions set practitioner_id = p_practitioner_id, room_id = v_room where id = v_s.id
      returning * into v_s;
    else
      update public.sessions set practitioner_id = p_practitioner_id where id = v_s.id returning * into v_s;
    end if;
  exception when exclusion_violation or sqlstate 'DKO02' or sqlstate 'DKO15' then
    -- taken meanwhile: by another booking committed first, or by a booking of the room's place
    get stacked diagnostics v_constraint = constraint_name, v_detail = pg_exception_detail;
    if v_constraint = 'sessions_practitioner_free' or v_detail = 'practitioner_taken' then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'practitioner_busy',
        'next', public.session_next_free_times(p_workspace_id, v_s.service_id, p_practitioner_id, v_s.starts_at, 1)),
        'this practitioner is not free then');
    end if;
    perform public.refuse('DKO08', '{"reason": "no_room"}'::jsonb, 'no room of this kind is free then');
  end;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object(
    'session_id', v_s.id, 'booking_id', v_b.id, 'practitioner_id', v_s.practitioner_id, 'room_id', v_s.room_id,
    'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'replayed', false));
end;
$fn$;
revoke execute on function public.appointment_reassign_v1(uuid, uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.appointment_reassign_v1(uuid, uuid, uuid, uuid, uuid) to authenticated;

-- ── the rules of a session ────────────────────────────────────────────────────────────────────────────────────────────
-- Runs with the rights of whoever writes the session. Every writer is a function with its definer's rights, so it may ask
-- session_practitioner_taken although no client can.
-- restates 1065
create or replace function public.sessions_rules()
returns trigger language plpgsql set search_path = public as $fn$
declare
  v_service public.services;
begin
  new.occupied := tstzrange(new.starts_at - make_interval(mins => new.buffer_before_minutes),
                            new.ends_at + make_interval(mins => new.buffer_after_minutes), '[)');
  select * into v_service from public.services s where s.id = new.service_id and s.workspace_id = new.workspace_id;
  if v_service.offered_as is null then
    raise exception 'a session is of a service offered as one' using errcode = 'DKO01', detail = 'service_not_offered';
  end if;
  if v_service.offered_as = 'appointment' and new.capacity <> 1 then
    raise exception 'an appointment holds one person' using errcode = 'DKO01', detail = 'appointment_capacity';
  end if;
  if new.room_id is null and coalesce(v_service.delivery, 'on_site') <> 'online' then
    raise exception 'a session on site has its room' using errcode = 'DKO01', detail = 'room_required';
  end if;
  if not exists (select 1 from public.session_practitioner_services ps
                  where ps.practitioner_id = new.practitioner_id and ps.service_id = new.service_id) then
    raise exception 'the practitioner gives this service' using errcode = 'DKO01', detail = 'practitioner_service';
  end if;
  if public.session_state_occupies(new.state) then
    if public.session_practitioner_taken(new.workspace_id, new.practitioner_id, new.occupied, new.id) then
      raise exception 'the practitioner is already taken then' using errcode = 'DKO02', detail = 'practitioner_taken';
    end if;
    -- Only the sessions are asked here, not session_room_taken: that one also counts the bookings of the room's place, and
    -- those are refused by session_shared_room_guard, after its lock and in its own words (DKO15). Asked here, they would
    -- be refused first as another class, and a timetable that skips a booked day would stop instead.
    if new.room_id is not null and exists (
         select 1 from public.sessions o
          where o.workspace_id = new.workspace_id and o.id <> new.id and o.room_id = new.room_id
            and public.session_state_occupies(o.state) and o.occupied && new.occupied) then
      raise exception 'the room is already taken then' using errcode = 'DKO02', detail = 'room_taken';
    end if;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.sessions_rules() from public, anon, authenticated;

select public.set_deskilo_schema_version(1263);
