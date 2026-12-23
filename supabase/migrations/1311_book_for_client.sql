-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (session_teachers_v1 answers one more column; session_book_for_client_options_v1 stays as it is, because it answers a
--  bare list in which an installed app takes every entry for an appointment: the classes come with v2)
--
-- The desk books any client into a coming class.
--
--   * session_book_for_client_v1 books a client, known or new, without checking them in. A full class puts them on its
--     waiting list; a class nothing pays for leaves the place open, as the walk-in does. Somebody who has a place, or
--     waits for one, keeps it: the answer says 'already' and nothing is written.
--   * session_client_place_v1 says beforehand what adding a client to a class does: book, or check in as well; the waiting
--     list; which pass pays, or what stays open.
--   * session_entitlement_payers is the one answer to what pays for a class, in the order it is taken. The booking takes
--     from it, the class prices and the line under the desk's choice read it.
--   * session_book_for_client_options_v2 lists the appointments and the classes with their coming dates.
--   * The clients of the desk include whoever was made there and has no booking yet; a visit counts once the person is
--     checked in; a check-in too early says when it opens; the desk reads every teacher's name and who did not agree to
--     be shown.
-- Refusals: DKN01; DKO08 with the reasons of a booking; DKO10; DKO14 unknown, too_early {opens_at}.

-- ── 1. what pays ────────────────────────────────────────────────────────────────────────────────────────────────────
-- What person [p_member_id] holds that pays for the session, in the order it is taken: what expires first, then the
-- oldest; and how many units each gives. Empty when nothing pays.
create or replace function public.session_entitlement_payers(p_workspace_id uuid, p_member_id uuid, p_session_id uuid)
returns table (entitlement_id uuid, units int, "position" int)
language sql stable security definer set search_path = public as $fn$
  with c as (
    select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date as day, sv.category_id,
           case when public.use_catalogue_on(p_workspace_id)
                then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end as hours
      from public.sessions s
      join public.workspaces w on w.id = s.workspace_id
      join public.services sv on sv.workspace_id = s.workspace_id and sv.id = s.service_id
     where s.workspace_id = p_workspace_id and s.id = p_session_id)
  select e.id, case when e.unit = 'hour' then c.hours else 1 end,
         row_number() over (order by e.valid_until nulls last, e.created_datetime, e.id)::int
    from c, public.session_entitlements e
   where e.workspace_id = p_workspace_id and e.member_id = p_member_id and e.state = 'active'
       and (e.unit = 'session' or (c.hours is not null and e.unit = 'hour'))
       and e.valid_from <= c.day and (e.valid_until is null or e.valid_until >= c.day)
       and (jsonb_array_length(coalesce(e.product -> 'category_ids', '[]'::jsonb)) = 0
            or (c.category_id is not null and e.product -> 'category_ids' ? c.category_id::text))
       and not exists (select 1 from public.session_entitlement_freezes f
                        where f.entitlement_id = e.id and c.day between f.from_date and f.to_date)
       and not exists (select 1 from public.session_place_purchases pp where pp.entitlement_id = e.id and pp.state <> 'paid')
       and (case when e.sessions_left is not null
                 then e.sessions_left >= case when e.unit = 'hour' then c.hours else 1 end
                 when (e.product ->> 'quota') is not null
                 then (select coalesce(sum(u.units), 0) from public.session_entitlement_uses u
                        where u.entitlement_id = e.id and u.state = 'used'
                          and date_trunc(e.product ->> 'quota_period', u.period_date)
                              = date_trunc(e.product ->> 'quota_period', c.day::timestamp))
                      + case when e.unit = 'hour' then c.hours else 1 end <= (e.product ->> 'quota')::int
                 else true end)
$fn$;
revoke execute on function public.session_entitlement_payers(uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1236
CREATE OR REPLACE FUNCTION public.session_entitlement_covers(p_workspace_id uuid, p_member_id uuid, p_session_id uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (select 1 from public.session_entitlement_payers(p_workspace_id, p_member_id, p_session_id));
$function$;
revoke execute on function public.session_entitlement_covers(uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1123, with the condition 1236 added to it
CREATE OR REPLACE FUNCTION public.session_entitlement_take(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_use public.session_entitlement_uses;
  v_booking public.session_bookings;
  v_day date;
  v_e public.session_entitlements;
  v_id uuid;
  v_used int;
  v_hours int;
  v_units int;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used';
  if v_use.id is not null then
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_use.entitlement_id, 'replayed', true);
  end if;
  select * into v_booking from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id for update;
  if v_booking.id is null then
    perform public.refuse('DKO03', '{"reason": "booking_unknown"}'::jsonb, 'no such booking');
  end if;
  -- the session's date in the business's time zone, and (the catalogue on) its hours
  select (s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date,
         case when public.use_catalogue_on(p_workspace_id)
              then greatest(coalesce(public.price_units_in('hour', s.starts_at, s.ends_at, p_workspace_id), 1), 1) end
    into v_day, v_hours
    from public.sessions s
    join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = p_workspace_id and s.id = v_booking.session_id;
  -- what may pay, in the order it is taken; each locked, then judged again under its lock
  for v_id in
    select p.entitlement_id from public.session_entitlement_payers(p_workspace_id, v_booking.member_id, v_booking.session_id) p
     order by p.position
  loop
    select * into v_e from public.session_entitlements e where e.id = v_id and e.state = 'active' for update;
    continue when v_e.id is null;
    v_units := case when v_e.unit = 'hour' then v_hours else 1 end;
    if v_e.sessions_left is not null then
      continue when v_e.sessions_left < v_units;
    elsif (v_e.product ->> 'quota') is not null then
      select coalesce(sum(u.units), 0)::int into v_used from public.session_entitlement_uses u
       where u.entitlement_id = v_e.id and u.state = 'used'
         and date_trunc(v_e.product ->> 'quota_period', u.period_date) = date_trunc(v_e.product ->> 'quota_period', v_day);
      continue when v_used + v_units > (v_e.product ->> 'quota')::int;
    end if;
    update public.session_entitlements set sessions_left = sessions_left - v_units where id = v_e.id and sessions_left is not null;
    insert into public.session_entitlement_uses (workspace_id, entitlement_id, booking_id, period_date, units)
    values (p_workspace_id, v_e.id, p_booking_id, v_day, v_units)
    returning * into v_use;
    update public.session_bookings set paid_kind = 'session_entitlement', paid_ref = v_use.id where id = p_booking_id;
    return jsonb_build_object('use_id', v_use.id, 'entitlement_id', v_e.id, 'replayed', false);
  end loop;
  perform public.refuse('DKO03', jsonb_build_object('reason', 'nothing_to_take', 'period_date', v_day),
    'the person holds nothing that pays for this session');
end;
$function$;
revoke execute on function public.session_entitlement_take(uuid, uuid) from public, anon, authenticated;

-- ── 2. when the check-in opens ──────────────────────────────────────────────────────────────────────────────────────
-- When people of a session starting at [p_starts_at] may be checked in: by themselves ('me'), or by the staff.
create or replace function public.session_check_in_opens_at(p_workspace_id uuid, p_starts_at timestamptz, p_via text)
returns timestamptz language sql stable security definer set search_path = public as $fn$
  select p_starts_at - public.session_setting_minutes(p_workspace_id,
    case when p_via = 'me' then 'sessions.self_check_in_minutes' else 'sessions.check_in_opens_minutes' end);
$fn$;
revoke execute on function public.session_check_in_opens_at(uuid, timestamptz, text) from public, anon, authenticated;

-- restates 1097
CREATE OR REPLACE FUNCTION public.session_check_in_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_via text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_me uuid;
  v_opens timestamptz;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'check_in',
    md5(concat_ws('|', auth.uid(), p_booking_id, p_via)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_s.state = 'completed' then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if v_s.state <> 'scheduled' then
    perform public.refuse('DKO14', '{"reason": "not_held"}'::jsonb, 'this session is not held');
  end if;
  v_opens := public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, p_via);
  if now() < v_opens then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'too_early', 'opens_at', v_opens), 'the check-in of this session is not open yet');
  end if;
  if now() > v_s.ends_at + public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes') then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'the attendance of this session is closed');
  end if;
  if v_b.state = 'attended' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'attended', 'checked_in_at', v_b.checked_in_at, 'replayed', false));
  end if;
  if v_b.state not in ('booked', 'held', 'no_show') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_booked', 'state', v_b.state),
      'this place is not booked');
  end if;
  -- the person never undoes what staff marked, and checks in only while the session is on
  if p_via = 'me' and v_b.state = 'no_show' then
    perform public.refuse('DKO14', '{"reason": "marked_absent"}'::jsonb, 'staff marked this place as not come');
  end if;
  if p_via = 'me' and now() > v_s.ends_at then
    perform public.refuse('DKO14', '{"reason": "closed"}'::jsonb, 'this session is over');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  update public.session_bookings
     set state = 'attended', held_until = null, checked_in_at = now(), checked_in_by = v_me, checked_in_via = p_via
   where id = v_b.id
  returning * into v_b;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'attended', 'checked_in_at', v_b.checked_in_at, 'replayed', false));
end;
$function$;
revoke execute on function public.session_check_in_core(uuid, uuid, uuid, text) from public, anon, authenticated;

-- ── 3. booking a client into a class ────────────────────────────────────────────────────────────────────────────────
-- Books client [p_member_id], or the new client named in [p_client], into class [p_session_id]; never checks in. The same
-- request answers the first booking. 'already' is true when the person had a place or waited for one before.
create or replace function public.session_book_for_client_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
  p_member_id uuid default null, p_client jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_s public.sessions;
  v_member uuid;
  v_b public.session_bookings;
  v_already boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  select * into v_s from public.sessions s
   where s.workspace_id = p_workspace_id and s.id = p_session_id and s.origin <> 'appointment';
  if p_request_id is null or v_s.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book_for_client',
    md5(concat_ws('|', 'class', auth.uid(), p_session_id, coalesce(p_member_id::text, 'new'), p_client ->> 'first_name',
                  p_client ->> 'last_name')));
  if v_done is not null then
    return v_done;
  end if;
  v_member := public.session_client_of(p_workspace_id, p_member_id, p_client);
  -- the person's lock, as the booking takes it: two requests for one person are judged one after the other
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_member::text, 0));
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = p_session_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'attended', 'no_show', 'waiting');
  v_already := v_b.id is not null;
  if not v_already then
    v_b := public.session_book_core(p_workspace_id, p_session_id, v_member, true,
                                   p_may_owe => public.session_may_leave_open(p_workspace_id, v_member));
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object(
    'booking_id', v_b.id, 'state', v_b.state, 'waiting_position', v_b.waiting_position, 'already', v_already,
    'member_id', v_member,
    'person', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member and m.status = 'active'),
    'check_in_open', now() >= public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, 'roster'),
    'replayed', false));
end;
$fn$;
revoke execute on function public.session_book_for_client_v1(uuid, uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.session_book_for_client_v1(uuid, uuid, uuid, uuid, jsonb) to authenticated;

-- What adding a client to class [p_session_id] does now, for whoever adds one: whether the check-in is open, whether the
-- class is full and has a waiting list, and the place [p_member_id] has already. What pays, or what stays open, is told
-- to whoever books for anyone only; somebody not made yet (no [p_member_id]) holds nothing.
create or replace function public.session_client_place_v1(p_workspace_id uuid, p_session_id uuid, p_member_id uuid default null)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_any boolean := public.session_books_for_anyone(p_workspace_id);
  v_opens timestamptz;
  v_out jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (v_any or (public.has_permission(p_workspace_id, 'checkInSessions')
                       and (p_member_id is null or public.session_client_is_mine(p_workspace_id, p_member_id)))) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  select * into v_s from public.sessions s
   where s.workspace_id = p_workspace_id and s.id = p_session_id and s.origin <> 'appointment';
  if v_s.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such session');
  end if;
  v_opens := public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, 'roster');
  v_out := jsonb_build_object(
    'starts_at', v_s.starts_at, 'check_in_opens_at', v_opens, 'check_in_open', now() >= v_opens,
    'full', public.session_places_taken(v_s.id) >= v_s.capacity,
    'waiting_list', (public.session_booking_rules(p_workspace_id, v_s.service_id) ->> 'waiting_list')::boolean,
    'booked_state', (select b.state from public.session_bookings b
                      where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id
                        and b.state in ('booked', 'held', 'attended', 'no_show', 'waiting') limit 1));
  if not v_any or coalesce(v_s.offered_price_minor, 0) = 0 then
    return v_out;
  end if;
  return v_out || jsonb_build_object(
    'price_minor', v_s.offered_price_minor, 'currency', v_s.currency,
    'stays_open', public.session_may_leave_open(p_workspace_id, p_member_id),
    'vat_percent', case when public.workspace_charges_vat(p_workspace_id) then (
      select public.vat_rate_percent_at(coalesce(sv.vat_rate_id, public.workspace_default_vat_rate_id(p_workspace_id)),
               (v_s.starts_at at time zone coalesce(nullif(w.timezone, ''), 'UTC'))::date)
        from public.services sv join public.workspaces w on w.id = sv.workspace_id
       where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id) end,
    'pays_with', case when public.feature_effective(p_workspace_id, 'sessionPasses') then (
      select jsonb_build_object('entitlement_id', e.id, 'name', e.product ->> 'name', 'unit', e.unit,
                                'sessions_left', e.sessions_left)
        from public.session_entitlement_payers(p_workspace_id, p_member_id, v_s.id) p
        join public.session_entitlements e on e.id = p.entitlement_id
       order by p.position limit 1) end);
end;
$fn$;
revoke execute on function public.session_client_place_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_client_place_v1(uuid, uuid, uuid) to authenticated;

-- What the caller may book for a client: the appointments as session_book_for_client_options_v1 answers them (none with
-- the appointments off), and for whoever books for anyone every class offered with its coming dates.
create or replace function public.session_book_for_client_options_v2(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_any boolean := public.session_books_for_anyone(p_workspace_id);
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (v_any or public.has_permission(p_workspace_id, 'bookOwnAppointments')) then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  return jsonb_build_object(
    'appointments', case when public.feature_effective(p_workspace_id, 'sessionAppointments')
                         then public.session_book_for_client_options_v1(p_workspace_id) else '[]'::jsonb end,
    'classes', case when not v_any then '[]'::jsonb else coalesce((
      select jsonb_agg(jsonb_build_object('id', sv.id, 'name', sv.name, 'dates', coalesce((
               select jsonb_agg(jsonb_build_object('session_id', s.id, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
                        'practitioner', (select p.display_name from public.session_practitioners p where p.id = s.practitioner_id),
                        'capacity', s.capacity, 'taken', public.session_places_taken(s.id)) order by s.starts_at, s.id)
                 from public.sessions s
                where s.workspace_id = p_workspace_id and s.service_id = sv.id and s.state = 'scheduled'
                  and s.origin <> 'appointment' and s.starts_at > now()), '[]'::jsonb)) order by lower(sv.name), sv.id)
        from public.services sv
       where sv.workspace_id = p_workspace_id and sv.active and sv.offered_as in ('class', 'course')), '[]'::jsonb) end);
end;
$fn$;
revoke execute on function public.session_book_for_client_options_v2(uuid) from public, anon;
grant execute on function public.session_book_for_client_options_v2(uuid) to authenticated;

-- ── 4. the clients and the teachers the desk reads ──────────────────────────────────────────────────────────────────
-- restates 1241: 5 of 110 lines change
CREATE OR REPLACE FUNCTION public.session_desk_customers_v1(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_all boolean;
  v_me uuid;
  v_today date;
  -- A bound on one answer: the table says when it is not every customer instead of reading a business without end.
  v_limit constant int := 2000;
  v_rows jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.session_books_for_anyone(p_workspace_id)
             or public.has_permission(p_workspace_id, 'viewRoster')
             or public.has_permission(p_workspace_id, 'checkInSessions')
             or public.has_permission(p_workspace_id, 'bookOwnAppointments')) then
    perform public.refuse('DKN01', null, 'reading the customers is not allowed');
  end if;
  v_all := public.session_books_for_anyone(p_workspace_id);
  v_me := public.session_caller_member(p_workspace_id);
  -- the business's day, not the database's: a pass valid until today is still held this evening in the business
  v_today := public.workspace_today(p_workspace_id);

  if v_all then
    select coalesce(jsonb_agg(c.row order by c.sort_name, c.id), '[]'::jsonb) into v_rows
      from (select m.id, lower(n.name) as sort_name,
                   jsonb_build_object(
                     'member_id', m.id,
                     'name', n.name,
                     'has_account', m.user_id is not null,
                     'last_visit', (select max(s.starts_at)
                                      from public.session_bookings b
                                      join public.sessions s on s.id = b.session_id
                                     where b.workspace_id = p_workspace_id and b.member_id = m.id
                                       and b.state = 'attended'),
                     'late_cancellations', (select count(*)
                                              from public.session_bookings b
                                             where b.workspace_id = p_workspace_id and b.member_id = m.id
                                               and b.state = 'cancelled' and b.cancelled_late is true),
                     'no_shows', (select count(*)
                                    from public.session_bookings b
                                   where b.workspace_id = p_workspace_id and b.member_id = m.id
                                     and b.state = 'no_show'),
                     'holdings', (select coalesce(jsonb_agg(jsonb_build_object(
                                           'entitlement_id', e.id,
                                           'name', e.product ->> 'name',
                                           'kind', e.product ->> 'kind',
                                           'state', e.state,
                                           'sessions_left', e.sessions_left,
                                           'valid_until', e.valid_until,
                                           'frozen_until', (select max(f.to_date)
                                                              from public.session_entitlement_freezes f
                                                             where f.workspace_id = p_workspace_id
                                                               and f.entitlement_id = e.id
                                                               and f.from_date <= v_today and f.to_date >= v_today))
                                         -- the one that ends first is the one the person uses first
                                         order by e.valid_until nulls last, e.id), '[]'::jsonb)
                                    from public.session_entitlements e
                                   where e.workspace_id = p_workspace_id and e.member_id = m.id
                                     and e.source_kind <> 'migrated'
                                     and e.state in ('pending', 'active')
                                     and (e.valid_until is null or e.valid_until >= v_today))) as row
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active'
               -- a client made at the desk is one from the start, before any booking or pass
               and ((m.origin = 'guest' and m.managed_by is not null)
                    or exists (select 1 from public.session_bookings b
                             where b.workspace_id = p_workspace_id and b.member_id = m.id)
                    or exists (select 1 from public.session_entitlements e
                                where e.workspace_id = p_workspace_id and e.member_id = m.id
                                  and e.source_kind <> 'migrated'))
             order by lower(n.name), m.id
             limit v_limit + 1) c;
  else
    -- a practitioner's own clients: the name and the last visit with them, nothing the desk alone reads
    select coalesce(jsonb_agg(c.row order by c.sort_name, c.id), '[]'::jsonb) into v_rows
      from (select m.id, lower(n.name) as sort_name,
                   jsonb_build_object(
                     'member_id', m.id,
                     'name', n.name,
                     'has_account', m.user_id is not null,
                     'last_visit', (select max(s.starts_at)
                                      from public.session_bookings b
                                      join public.sessions s on s.id = b.session_id
                                      join public.session_practitioners p on p.id = s.practitioner_id
                                     where b.workspace_id = p_workspace_id and b.member_id = m.id
                                       and p.member_id = v_me
                                       and b.state = 'attended')) as row
              from public.members m
              cross join lateral (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                                           as name) n
             where m.workspace_id = p_workspace_id and m.status = 'active'
               and public.session_client_is_mine(p_workspace_id, m.id)
             order by lower(n.name), m.id
             limit v_limit + 1) c;
  end if;

  return jsonb_build_object(
    'scope', case when v_all then 'all' else 'own' end,
    'complete', jsonb_array_length(v_rows) <= v_limit,
    'customers', case when jsonb_array_length(v_rows) <= v_limit then v_rows
                      else (select jsonb_agg(x.r order by x.i) from jsonb_array_elements(v_rows) with ordinality x (r, i)
                             where x.i <= v_limit) end);
end;
$function$;
revoke execute on function public.session_desk_customers_v1(uuid) from public, anon;
grant execute on function public.session_desk_customers_v1(uuid) to authenticated;

-- The names of the teachers: every one for whoever books for anyone, with who did not agree to be shown; for everybody
-- else only those who agreed. A new column needs the function made anew.
-- restates 1103
drop function if exists public.session_teachers_v1(uuid);
create function public.session_teachers_v1(p_workspace_id uuid)
returns table (practitioner_id uuid, name text, agreed boolean)
language sql stable security definer set search_path = public as $fn$
  select p.id, p.display_name, p.public_consent
    from public.session_practitioners p
   where p.workspace_id = p_workspace_id
     and (p.public_consent or public.session_books_for_anyone(p_workspace_id))
     and p.retired_at is null
     and public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$fn$;
revoke execute on function public.session_teachers_v1(uuid) from public, anon;
grant execute on function public.session_teachers_v1(uuid) to authenticated;

select public.set_deskilo_schema_version(1311);