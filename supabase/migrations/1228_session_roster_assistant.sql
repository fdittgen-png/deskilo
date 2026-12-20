-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (six cores split out of the app's roster, attendance, walk-in, client and booking commands, which keep their
-- parameters, rights and answers; eight assistant operations with one helper each for rights and a confirmation
-- target; the catalogue restated as generated; no row changes)
--
-- #5256 (studio S6, parent #3644) -- the practitioner's day and roster for a person's assistant. An assistant acting
-- for a person does at the door and on the practitioner's phone what that person may do in the app: list the sessions
-- of a day, read a session's roster, check a person in, mark a person as not come, add a walk-in, find a client and
-- book an appointment for one. The app's commands refuse an assistant's token (they ask for a native one), so each
-- operation is its own handler: it asks the same right the app asks (viewRoster; checkInSessions; bookOwnAppointments,
-- or booking for anyone), keeps the once-only request id and runs the same core as the app. Where no core existed, the
-- body after the app's own gate moves into one, and the app's command calls it after that gate, answering as before;
-- the check-in has its core already (1097).
--   * A new client is made only after the person confirmed it in the app: its own operation (create_client), marked
--     for confirmation as the other creating operations are. The walk-in and the booking for a client take an existing
--     person only.
--   * A refusal of a core (DKO03, DKO08, DKO10, DKO14) is the assistant's refusal with the same reason; a right missing
--     is forbidden, the feature off not exposed.
--   * A person's name leaves as the optional display field name, as everywhere else: sent only when the installation,
--     the workspace's policy and the person's consent all allow it.
-- An app of the last release calls the same commands with the same parameters and reads the same answers.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) <> length(p_old) then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public;

-- ── 1. the cores the app and the assistant share ───────────────────────────────────────────────────────────────────
-- The sessions of a span of at most fourteen days: the caller's own as a linked practitioner (p_mine), or all of them;
-- each with its places booked and checked in.
create or replace function public.session_my_day_core(p_workspace_id uuid, p_from timestamptz, p_to timestamptz,
  p_mine boolean)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 14) then
    perform public.refuse('DKO14', '{"reason": "span"}'::jsonb, 'a day list covers at most fourteen days');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'state', s.state,
             'service', sv.name, 'practitioner', p.display_name, 'room', r.name, 'capacity', s.capacity,
             'booked', (select count(*) from public.session_bookings b
                         where b.session_id = s.id and b.state in ('booked', 'held', 'attended', 'no_show')),
             'attended', (select count(*) from public.session_bookings b
                           where b.session_id = s.id and b.state = 'attended'))
           order by s.starts_at, s.id)
      from public.sessions s
      join public.services sv on sv.id = s.service_id
      join public.session_practitioners p on p.id = s.practitioner_id
      left join public.session_rooms r on r.id = s.room_id
     where s.workspace_id = p_workspace_id and s.state in ('scheduled', 'completed')
       and s.starts_at < p_to and s.ends_at > p_from
       and (not coalesce(p_mine, true) or p.member_id = v_me)), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_my_day_core(uuid, timestamptz, timestamptz, boolean) from public, anon, authenticated;

-- A session and its places: each person's name, state and check-in. Waiting and cancelled places are not on it.
create or replace function public.session_roster_core(p_workspace_id uuid, p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or v_s.state not in ('scheduled', 'completed') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object(
    'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'state', v_s.state,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'practitioner', (select p.display_name from public.session_practitioners p where p.id = v_s.practitioner_id),
    'room', (select r.name from public.session_rooms r where r.id = v_s.room_id),
    'capacity', v_s.capacity,
    'closes_at', v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
               'booking_id', b.id, 'member_id', b.member_id,
               'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
               'state', b.state, 'checked_in_at', b.checked_in_at, 'checked_in_via', b.checked_in_via)
             order by coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''), b.id)
        from public.session_bookings b join public.members m on m.id = b.member_id
       where b.workspace_id = p_workspace_id and b.session_id = v_s.id
         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb));
end;
$fn$;
revoke execute on function public.session_roster_core(uuid, uuid) from public, anon, authenticated;

-- p_came false: a booked or attended place is marked not come; true: a place marked not come is booked again.
create or replace function public.session_mark_attendance_core(p_workspace_id uuid, p_request_id uuid,
  p_booking_id uuid, p_came boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_state text;
begin
  if p_request_id is null or p_came is null or not exists (select 1 from public.session_bookings b
                                           where b.workspace_id = p_workspace_id and b.id = p_booking_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'attendance',
    md5(concat_ws('|', auth.uid(), p_booking_id, p_came)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.id = p_booking_id;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if now() < v_s.starts_at then
    perform public.refuse('DKO14', '{"reason": "too_early"}'::jsonb, 'nobody is marked absent before the start');
  end if;
  v_state := case when p_came then 'booked' else 'no_show' end;
  if v_b.state = v_state or (p_came and v_b.state = 'attended') then
    return public.session_request_end(p_workspace_id, p_request_id,
      jsonb_build_object('booking_id', v_b.id, 'state', v_b.state, 'replayed', false));
  end if;
  if v_b.state not in ('booked', 'held', 'attended', 'no_show') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_booked', 'state', v_b.state),
      'this place is not booked');
  end if;
  update public.session_bookings
     set state = v_state, held_until = null, checked_in_at = null, checked_in_by = null, checked_in_via = null
   where id = v_b.id;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'state', v_state, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_mark_attendance_core(uuid, uuid, uuid, boolean) from public, anon, authenticated;

-- A client found by name, at most twenty, with the name only and when the caller's own practitioner last had them in a
-- session. Who neither books for anyone nor sees the directory finds their own clients only.
create or replace function public.session_clients_core(p_workspace_id uuid, p_query text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_me uuid;
  v_all boolean;
begin
  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  -- who neither books for anyone nor sees the directory finds their own clients only
  v_all := public.session_books_for_anyone(p_workspace_id) or public.has_permission(p_workspace_id, 'viewDirectory');
  v_query := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', c.id, 'name', c.name, 'last_with_me', c.last_with_me)
                     order by lower(c.name), c.id)
      from (select m.id, n.name,
                   (select max(s.starts_at)
                      from public.session_bookings b
                      join public.sessions s on s.id = b.session_id
                      join public.session_practitioners p on p.id = s.practitioner_id
                     where b.workspace_id = p_workspace_id and b.member_id = m.id and p.member_id = v_me
                       and s.starts_at < now() and b.state in ('booked', 'attended', 'no_show')) as last_with_me
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active' and n.name ilike '%' || v_query || '%'
               and (v_all or public.session_client_is_mine(p_workspace_id, m.id))
             order by lower(n.name), m.id
             limit 20) c), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_clients_core(uuid, text) from public, anon, authenticated;

-- One appointment for a client: p_whom names an existing person (member_id) or a new one by name (client). A holder of
-- bookOwnAppointments alone books with the practitioner linked to them, and with no other.
create or replace function public.appointment_book_for_client_core(p_workspace_id uuid, p_request_id uuid,
  p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamptz, p_whom jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member_id uuid := (p_whom ->> 'member_id')::uuid;
  v_client jsonb := nullif(p_whom -> 'client', 'null'::jsonb);
  v_done jsonb;
  v_member uuid;
  v_answer jsonb;
begin
  if not public.session_books_for_anyone(p_workspace_id) and not exists (
       select 1 from public.session_practitioners p
        where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.retired_at is null
          and p.member_id = public.session_caller_member(p_workspace_id)) then
    perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book_for_client',
    md5(concat_ws('|', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  coalesce(v_member_id::text, 'new'), v_client ->> 'first_name', v_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  v_member := public.session_client_of(p_workspace_id, v_member_id, v_client);
  v_answer := public.appointment_book_core(p_workspace_id, md5(p_request_id::text || ':book')::uuid, p_service_id,
                                           p_practitioner_id, p_starts_at, v_member);
  return public.session_request_end(p_workspace_id, p_request_id, (v_answer - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'client', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));
end;
$fn$;
revoke execute on function public.appointment_book_for_client_core(uuid, uuid, uuid, uuid, timestamptz, jsonb)
  from public, anon, authenticated;

-- An existing client, or a new one with a name only, booked into a session and checked in from the roster in one step.
create or replace function public.session_walk_in_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
  p_member_id uuid, p_client jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_member uuid;
  v_b public.session_bookings;
  v_in jsonb;
begin
  if p_request_id is null or not exists (select 1 from public.sessions s
                                           where s.workspace_id = p_workspace_id and s.id = p_session_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'walk_in',
    md5(concat_ws('|', auth.uid(), p_session_id, coalesce(p_member_id::text, 'new'), p_client ->> 'first_name',
                  p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  -- a person already in the session is checked in on their own place, never booked twice; anyone else is a client
  -- the caller may book for, or a new one
  if p_member_id is not null and exists (
       select 1 from public.session_bookings b
        where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = p_member_id
          and b.state in ('booked', 'held', 'attended', 'no_show')) then
    v_member := p_member_id;
  else
    v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'attended', 'no_show');
  if v_b.id is null then
    v_b := public.session_book_core(p_workspace_id, p_session_id, v_member, false, true);
  end if;
  v_in := public.session_check_in_core(p_workspace_id, md5(p_request_id::text || ':in')::uuid, v_b.id, 'roster');
  return public.session_request_end(p_workspace_id, p_request_id, (v_in - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'person', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));
end;
$fn$;
revoke execute on function public.session_walk_in_core(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 2. the app's commands call their core after their own gate ─────────────────────────────────────────────────────
-- Each patch moves the body after the gate into the core above, word for word; the gate, the signature and the grants
-- stay. A miss raises: nothing is half patched.
do $patch$
declare
  v_def text := pg_get_functiondef('public.session_my_day_v1(uuid, timestamptz, timestamptz, boolean)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_me uuid;
begin$o$,
    $n$begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if p_from is null or p_to is null or p_to <= p_from or p_to - p_from > make_interval(days => 14) then
    perform public.refuse('DKO14', '{"reason": "span"}'::jsonb, 'a day list covers at most fourteen days');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  return coalesce((
    select jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'state', s.state,
             'service', sv.name, 'practitioner', p.display_name, 'room', r.name, 'capacity', s.capacity,
             'booked', (select count(*) from public.session_bookings b
                         where b.session_id = s.id and b.state in ('booked', 'held', 'attended', 'no_show')),
             'attended', (select count(*) from public.session_bookings b
                           where b.session_id = s.id and b.state = 'attended'))
           order by s.starts_at, s.id)
      from public.sessions s
      join public.services sv on sv.id = s.service_id
      join public.session_practitioners p on p.id = s.practitioner_id
      left join public.session_rooms r on r.id = s.room_id
     where s.workspace_id = p_workspace_id and s.state in ('scheduled', 'completed')
       and s.starts_at < p_to and s.ends_at > p_from
       and (not coalesce(p_mine, true) or p.member_id = v_me)), '[]'::jsonb);$o$,
    $n$  return public.session_my_day_core(p_workspace_id, p_from, p_to, p_mine);$n$);
  if v_def is null then
    raise exception '#5256: the body of session_my_day_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_roster_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_s public.sessions;
begin$o$,
    $n$begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  if v_s.id is null or v_s.state not in ('scheduled', 'completed') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  return jsonb_build_object(
    'session_id', v_s.id, 'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'state', v_s.state,
    'service', (select sv.name from public.services sv where sv.id = v_s.service_id),
    'practitioner', (select p.display_name from public.session_practitioners p where p.id = v_s.practitioner_id),
    'room', (select r.name from public.session_rooms r where r.id = v_s.room_id),
    'capacity', v_s.capacity,
    'closes_at', v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes'),
    'places', coalesce((
      select jsonb_agg(jsonb_build_object(
               'booking_id', b.id, 'member_id', b.member_id,
               'person', coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
               'state', b.state, 'checked_in_at', b.checked_in_at, 'checked_in_via', b.checked_in_via)
             order by coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''), b.id)
        from public.session_bookings b join public.members m on m.id = b.member_id
       where b.workspace_id = p_workspace_id and b.session_id = v_s.id
         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb));$o$,
    $n$  return public.session_roster_core(p_workspace_id, p_session_id);$n$);
  if v_def is null then
    raise exception '#5256: the body of session_roster_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_mark_attendance_v1(uuid, uuid, uuid, boolean)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_state text;
begin$o$,
    $n$begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if p_request_id is null or p_came is null or not exists (select 1 from public.session_bookings b
                                           where b.workspace_id = p_workspace_id and b.id = p_booking_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'attendance',
    md5(concat_ws('|', auth.uid(), p_booking_id, p_came)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.id = p_booking_id;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if now() < v_s.starts_at then
    perform public.refuse('DKO14', '{"reason": "too_early"}'::jsonb, 'nobody is marked absent before the start');
  end if;
  v_state := case when p_came then 'booked' else 'no_show' end;
  if v_b.state = v_state or (p_came and v_b.state = 'attended') then
    return public.session_request_end(p_workspace_id, p_request_id,
      jsonb_build_object('booking_id', v_b.id, 'state', v_b.state, 'replayed', false));
  end if;
  if v_b.state not in ('booked', 'held', 'attended', 'no_show') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_booked', 'state', v_b.state),
      'this place is not booked');
  end if;
  update public.session_bookings
     set state = v_state, held_until = null, checked_in_at = null, checked_in_by = null, checked_in_via = null
   where id = v_b.id;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'state', v_state, 'replayed', false));$o$,
    $n$  return public.session_mark_attendance_core(p_workspace_id, p_request_id, p_booking_id, p_came);$n$);
  if v_def is null then
    raise exception '#5256: the body of session_mark_attendance_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_clients_v1(uuid, text)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_query text := btrim(coalesce(p_query, ''));
  v_me uuid;
  v_all boolean;
begin$o$,
    $n$begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if char_length(v_query) < 2 then
    return '[]'::jsonb;
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  -- who neither books for anyone nor sees the directory finds their own clients only
  v_all := public.session_books_for_anyone(p_workspace_id) or public.has_permission(p_workspace_id, 'viewDirectory');
  v_query := replace(replace(replace(v_query, '\', '\\'), '%', '\%'), '_', '\_');
  return coalesce((
    select jsonb_agg(jsonb_build_object('member_id', c.id, 'name', c.name, 'last_with_me', c.last_with_me)
                     order by lower(c.name), c.id)
      from (select m.id, n.name,
                   (select max(s.starts_at)
                      from public.session_bookings b
                      join public.sessions s on s.id = b.session_id
                      join public.session_practitioners p on p.id = s.practitioner_id
                     where b.workspace_id = p_workspace_id and b.member_id = m.id and p.member_id = v_me
                       and s.starts_at < now() and b.state in ('booked', 'attended', 'no_show')) as last_with_me
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active' and n.name ilike '%' || v_query || '%'
               and (v_all or public.session_client_is_mine(p_workspace_id, m.id))
             order by lower(n.name), m.id
             limit 20) c), '[]'::jsonb);$o$,
    $n$  return public.session_clients_core(p_workspace_id, p_query);$n$);
  if v_def is null then
    raise exception '#5256: the body of session_clients_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.appointment_book_for_client_v1(uuid, uuid, uuid, uuid, timestamptz, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_done jsonb;
  v_any boolean;
  v_member uuid;
  v_answer jsonb;
begin$o$,
    $n$declare
  v_any boolean;
begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  -- a holder of bookOwnAppointments alone books with the practitioner linked to them, and with no other
  if not v_any and not exists (
       select 1 from public.session_practitioners p
        where p.workspace_id = p_workspace_id and p.id = p_practitioner_id and p.retired_at is null
          and p.member_id = public.session_caller_member(p_workspace_id)) then
    perform public.refuse('DKO08', '{"reason": "own_only"}'::jsonb, 'only one''s own appointments are booked here');
  end if;
  if p_request_id is null then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book_for_client',
    md5(concat_ws('|', auth.uid(), p_service_id, coalesce(p_practitioner_id::text, 'anyone'), p_starts_at,
                  coalesce(p_member_id::text, 'new'), p_client ->> 'first_name', p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  v_answer := public.appointment_book_core(p_workspace_id, md5(p_request_id::text || ':book')::uuid, p_service_id,
                                           p_practitioner_id, p_starts_at, v_member);
  return public.session_request_end(p_workspace_id, p_request_id, (v_answer - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'client', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));$o$,
    $n$  return public.appointment_book_for_client_core(p_workspace_id, p_request_id, p_service_id, p_practitioner_id,
    p_starts_at, jsonb_build_object('member_id', p_member_id, 'client', p_client));$n$);
  if v_def is null then
    raise exception '#5256: the body of appointment_book_for_client_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

do $patch$
declare
  v_def text := pg_get_functiondef('public.session_walk_in_v1(uuid, uuid, uuid, uuid, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def, $o$declare
  v_done jsonb;
  v_member uuid;
  v_b public.session_bookings;
  v_in jsonb;
begin$o$,
    $n$begin$n$);
  v_def := pg_temp.anchor_replace(v_def, $o$  if p_request_id is null or not exists (select 1 from public.sessions s
                                           where s.workspace_id = p_workspace_id and s.id = p_session_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'walk_in',
    md5(concat_ws('|', auth.uid(), p_session_id, coalesce(p_member_id::text, 'new'), p_client ->> 'first_name',
                  p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  -- a person already in the session is checked in on their own place, never booked twice; anyone else is a client
  -- the caller may book for, or a new one
  if p_member_id is not null and exists (
       select 1 from public.session_bookings b
        where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = p_member_id
          and b.state in ('booked', 'held', 'attended', 'no_show')) then
    v_member := p_member_id;
  else
    v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'attended', 'no_show');
  if v_b.id is null then
    v_b := public.session_book_core(p_workspace_id, p_session_id, v_member, false, true);
  end if;
  v_in := public.session_check_in_core(p_workspace_id, md5(p_request_id::text || ':in')::uuid, v_b.id, 'roster');
  return public.session_request_end(p_workspace_id, p_request_id, (v_in - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'person', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));$o$,
    $n$  return public.session_walk_in_core(p_workspace_id, p_request_id, p_session_id, p_member_id, p_client);$n$);
  if v_def is null then
    raise exception '#5256: the body of session_walk_in_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end;
$patch$;

-- ── 3. the assistant's operations ──────────────────────────────────────────────────────────────────────────────────
-- The rights the app asks of whoever finds a client (session_clients_v1): checking people in, booking one's own
-- appointments, or booking for any practitioner.
create or replace function public.mcp_session_may_find_clients(c public.mcp_call_context)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.has_permission(c.workspace_id, 'checkInSessions')
      or public.has_permission(c.workspace_id, 'bookOwnAppointments')
      or public.session_books_for_anyone(c.workspace_id)
$fn$;
revoke execute on function public.mcp_session_may_find_clients(public.mcp_call_context) from public, anon, authenticated;

-- Who may make a new client, as the app's two commands that make one ask it: whoever checks people in (the walk-in),
-- or, with the appointments on, whoever books for any practitioner or books their own appointments with a practitioner
-- linked to them (the booking for a client).
create or replace function public.mcp_session_may_create_client(c public.mcp_call_context)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.has_permission(c.workspace_id, 'checkInSessions')
      or (public.feature_effective(c.workspace_id, 'sessionAppointments')
          and (public.session_books_for_anyone(c.workspace_id)
               or (public.has_permission(c.workspace_id, 'bookOwnAppointments')
                   and exists (select 1 from public.session_practitioners p
                                where p.workspace_id = c.workspace_id and p.retired_at is null
                                  and p.member_id = public.session_caller_member(c.workspace_id)))))
$fn$;
revoke execute on function public.mcp_session_may_create_client(public.mcp_call_context) from public, anon, authenticated;

-- The person's name of an answer as the optional display field name: [p_key] becomes name.
create or replace function public.mcp_session_named(p_value jsonb, p_key text)
returns jsonb language sql immutable set search_path = public as $fn$
  select (p_value - p_key) || jsonb_build_object('name', p_value -> p_key)
$fn$;
revoke execute on function public.mcp_session_named(jsonb, text) from public, anon, authenticated;

create or replace function public.mcp_op_list_roster_sessions(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_from timestamptz := public.mcp_time_arg(p_args, 'from');
  v_to timestamptz := public.mcp_time_arg(p_args, 'to');
  v_mine boolean := coalesce((p_args ->> 'mine')::boolean, true);
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'viewRoster') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', jsonb_build_object('items',
      public.session_my_day_core(c.workspace_id, v_from, v_to, v_mine)));
  exception when sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_list_roster_sessions(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_get_session_roster(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_roster jsonb;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'viewRoster') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    v_roster := public.session_roster_core(c.workspace_id, v_session);
  exception when sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
  return public.mcp_outcome('completed', v_roster || jsonb_build_object('places', (
    select coalesce(jsonb_agg(public.mcp_session_named(p, 'person') order by o), '[]'::jsonb)
      from jsonb_array_elements(v_roster -> 'places') with ordinality x(p, o))));
end;
$fn$;
revoke execute on function public.mcp_op_get_session_roster(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_check_in_participant(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_booking uuid := public.mcp_uuid_arg(p_args, 'booking_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'checkInSessions') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  if not exists (select 1 from public.session_bookings b where b.workspace_id = c.workspace_id and b.id = v_booking) then
    return public.mcp_session_refused('DKO14', '{"reason": "unknown"}');
  end if;
  begin
    return public.mcp_outcome('completed',
      public.session_check_in_core(c.workspace_id, c.request_id, v_booking, 'roster'));
  exception when sqlstate 'DKO10' or sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_check_in_participant(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_mark_not_come(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_booking uuid := public.mcp_uuid_arg(p_args, 'booking_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'checkInSessions') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed',
      public.session_mark_attendance_core(c.workspace_id, c.request_id, v_booking, false));
  exception when sqlstate 'DKO10' or sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_mark_not_come(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_add_walk_in(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.has_permission(c.workspace_id, 'checkInSessions') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.mcp_session_named(
      public.session_walk_in_core(c.workspace_id, c.request_id, v_session, v_member, null), 'person'));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' or sqlstate 'DKO14' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_add_walk_in(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_find_clients(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_find_clients(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- a name the workspace does not disclose to the assistant is not searched on either: the search finds nobody
  if nullif(btrim(p_args ->> 'name'), '') is not null
     and not 'name' = any (public.mcp_disclosed_fields(c.operation, c.workspace_id)) then
    return public.mcp_outcome('completed', jsonb_build_object('items', '[]'::jsonb));
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items',
    public.session_clients_core(c.workspace_id, p_args ->> 'name')));
end;
$fn$;
revoke execute on function public.mcp_op_find_clients(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_book_appointment_for_client(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_service uuid := public.mcp_uuid_arg(p_args, 'service_id');
  v_practitioner uuid := public.mcp_uuid_arg(p_args, 'practitioner_id', false);
  v_starts timestamptz := public.mcp_time_arg(p_args, 'starts_at');
  v_member uuid := public.mcp_uuid_arg(p_args, 'member_id');
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessionAppointments') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.session_books_for_anyone(c.workspace_id)
     and not public.has_permission(c.workspace_id, 'bookOwnAppointments') then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.mcp_session_named(
      public.appointment_book_for_client_core(c.workspace_id, c.request_id, v_service, v_practitioner, v_starts,
                                              jsonb_build_object('member_id', v_member)), 'client'));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    if v_refused #>> '{data,reason}' = 'taken' then
      v_refused := jsonb_set(v_refused, '{data,next}', coalesce(v_detail::jsonb -> 'next', '[]'::jsonb));
    end if;
    return v_refused;
  end;
end;
$fn$;
revoke execute on function public.mcp_op_book_appointment_for_client(public.mcp_call_context, jsonb)
  from public, anon, authenticated;

-- What the person confirms before a new client is made: the name, cleaned as it will be stored. A name that cleans to
-- nothing is refused before anyone is asked.
create or replace function public.mcp_target_create_client(p_workspace_id uuid, p_args jsonb)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_name text;
begin
  perform public.mcp_setup_arguments(p_args, array['workspace_id', 'request_id', 'first_name', 'last_name']);
  v_name := public.managed_identity_name(public.managed_identity_clean(jsonb_strip_nulls(jsonb_build_object(
    'first_name', p_args ->> 'first_name', 'last_name', p_args ->> 'last_name'))));
  if v_name = '' then
    perform public.refuse('DKS02', '{"reason": "client_name"}'::jsonb, 'a new client needs a name');
  end if;
  return jsonb_build_object('kind', 'member', 'name', v_name, 'revision', '');
end;
$fn$;
revoke execute on function public.mcp_target_create_client(uuid, jsonb) from public, anon, authenticated;

-- Runs only after the person confirmed the name in the app, and once per request id: the dispatcher answers a retry
-- with the first answer, so a second client is never made.
create or replace function public.mcp_op_create_client(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_create_client(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    v_member := public.session_client_create(c.workspace_id, jsonb_build_object(
      'first_name', p_args ->> 'first_name', 'last_name', p_args ->> 'last_name'));
  exception when sqlstate 'DKO08' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
  return public.mcp_outcome('completed', jsonb_build_object('created', true, 'member_id', v_member,
    'name', (select m.managed_name from public.members m where m.id = v_member)));
end;
$fn$;
revoke execute on function public.mcp_op_create_client(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- ── 4. the catalogue ───────────────────────────────────────────────────────────────────────────────────────────────
-- the assistant's roster, attendance and client operations (dart run tool/build_mcp_contract.dart)
-- restates 1197: 1 of 8 lines change
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1228);
