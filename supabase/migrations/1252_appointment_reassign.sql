-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one more operation in the session request ledger; one reader of a practitioner's hours; one command; no row changes.
--  An app of the last release books, moves and cancels appointments as before: nothing it calls changes.)
--
-- The studio's desk reassigns an appointment to another practitioner. Until now an appointment kept the practitioner it
-- was booked with: only the person themselves moved it (reschedule_appointment_once), and only while its free
-- cancellation lasted. The desk now hands one over -- a practitioner off sick, a client who asks for someone else --
-- at the same time, keeping the room or taking another free one.
--   * appointment_reassign_v1(session, practitioner, room): whoever books for any practitioner (session_books_for_anyone:
--     managing the reservations or the services) hands an appointment still to come to another practitioner. A holder
--     of bookOwnAppointments only, who books for their own clients with themselves, is refused; so is anyone else.
--   * The new practitioner gives the service, works at that time (their hours of that day, less what they marked as not
--     available) and is free then, buffers included; the room is kept unless another is named, and the one named is a
--     room of the service's kind, free then.
--   * One statement moves the appointment: the session's practitioner (and room) change in place, so the old slot is
--     released only as the new one is taken, under the same exclusion constraints and the same room guard every booking
--     goes through (sessions_practitioner_free, sessions_room_free, the shared-room guard). The booking, its deposit
--     and its invoices stay as they are: the person still has the same appointment, given by someone else.
--   * Asked again with the same request id and the same appointment, practitioner and room, the same answer; the same
--     id for another one is refused (session_requests, as the booking commands).
-- Refusals: DKN01 the appointments are off, the call is an assistant's, or the caller has no right to book; DKO08 the
-- reassignment refused (reason: own_only for a holder of bookOwnAppointments only, not_allowed, not_movable,
-- not_delivered, practitioner_busy with the practitioner's next free time, no_room); DKO10 the request id holds
-- another request.

-- the request ledger of the session commands keeps the reassignments too
alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back', 'reassign'));

-- ── whether a practitioner works at a time ───────────────────────────────────────────────────────────────────────────
-- The hours of the day [p_from] falls on, read as session_free_times_core reads them: the weekly pattern and the dated
-- exceptions, less what is marked as not available, each wall time read on the business's clock; a closure day has
-- none. Whether the practitioner is free then is the sessions' own constraint, not this.
create or replace function public.session_practitioner_works(p_workspace_id uuid, p_practitioner_id uuid,
                                                             p_from timestamptz, p_to timestamptz)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
  v_day date;
  v_open tstzmultirange := '{}';
  v_shut tstzmultirange := '{}';
  v_a timestamptz;
  v_z timestamptz;
  h record;
begin
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  if v_zone is null or p_from is null or p_to is null or p_from >= p_to then
    return false;
  end if;
  v_day := (p_from at time zone v_zone)::date;
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = v_day) then
    return false;
  end if;
  for h in
    select x.starts, x.ends, x.available from public.session_practitioner_hours x
     where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
       and (x.on_date = v_day or x.weekday = extract(isodow from v_day)::int)
  loop
    v_a := (public.session_wall_instant(v_day, h.starts, v_zone, 'earlier')).instant;
    v_z := (public.session_wall_instant(v_day, h.ends, v_zone, 'later')).instant;
    if v_a < v_z then
      if h.available then
        v_open := v_open + tstzmultirange(tstzrange(v_a, v_z, '[)'));
      else
        v_shut := v_shut + tstzmultirange(tstzrange(v_a, v_z, '[)'));
      end if;
    end if;
  end loop;
  return (v_open - v_shut) @> tstzrange(p_from, p_to, '[)');
end;
$fn$;
revoke execute on function public.session_practitioner_works(uuid, uuid, timestamptz, timestamptz)
  from public, anon, authenticated;

-- ── the desk's reassignment ──────────────────────────────────────────────────────────────────────────────────────────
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
     or exists (select 1 from public.sessions o
                 where o.workspace_id = p_workspace_id and o.id <> v_s.id and o.practitioner_id = p_practitioner_id
                   and public.session_state_occupies(o.state) and o.occupied && v_s.occupied) then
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

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1252);
