-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (no signature changes. An app of the last release shows a class of the timetable with its price and books it with what
--  the person holds, as it already did for a session that had a price; its places left count the people checked in)
--
-- A class made by the timetable costs what its service costs, so a pass pays the place and goes down by one, and every
-- reader counts the same places.
--
--   * session_prices_follow gives the sessions of a class still to come, that nobody booked, the price of their service in
--     the business's currency; a service at 0 leaves them without a price (free). The timetable calls it for the sessions
--     it makes, and a change of a service's price calls it at once.
--   * A session with any booking that is not cancelled keeps the price it has: a place, a hold, an offer, and the waiting
--     list too, because a person who waits may be given a place that is then paid for.
--   * A session of a course has no price of its own: the course is booked whole, and each of its sessions would take a pass.
--     A session already begun, a session of an appointment and anything that is no class keep what they have.
--   * session_places_taken is the one count of the places of a session.
--   * The sessions still to come that nobody booked get their price here. What was booked as free stays free.

-- ── 1. the places of a session ───────────────────────────────────────────────────────────────────────────────────────
-- How many places of [p_session_id] are taken: booked, held for a payment, offered to somebody from the waiting list, or
-- used by a person already checked in. Nobody waiting, cancelled or marked absent counts.
create or replace function public.session_places_taken(p_session_id uuid)
returns int language sql stable security definer set search_path = public as $fn$
  select count(*)::int from public.session_bookings b
   where b.session_id = p_session_id and b.state in ('booked', 'held', 'offered', 'attended');
$fn$;
revoke execute on function public.session_places_taken(uuid) from public, anon, authenticated;

-- restates 1093
CREATE OR REPLACE FUNCTION public.session_places_core(p_workspace_id uuid, p_from timestamp with time zone, p_to timestamp with time zone)
 RETURNS TABLE(session_id uuid, taken integer, waiting integer)
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select s.id,
         public.session_places_taken(s.id),
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state = 'waiting')
    from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled'
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= make_interval(days => 62)
$function$;
revoke execute on function public.session_places_core(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- restates 1265
CREATE OR REPLACE FUNCTION public.class_feed_v1(p_workspace uuid DEFAULT NULL::uuid, p_offset integer DEFAULT 0, p_booking uuid DEFAULT NULL::uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  actor uuid := public.class_account_v1();
  result jsonb;
begin
  if p_workspace is not null then perform public.session_timetable_guard(p_workspace); end if;
  select jsonb_build_object(
    'enabled',exists(select from public.class_public_workspaces where workspace_id=p_workspace),
    'configure',p_workspace is not null and public.has_permission(p_workspace,'workspaceSettings'),
    'teachers',coalesce((select jsonb_agg(jsonb_build_object('id',p.id,'workspace',w.id,'name',w.name,
        'enabled',exists(select from public.class_teacher_opt_ins t where t.practitioner_id=p.id and t.account_id=actor and t.member_id=m.id)))
      from public.session_practitioners p join public.members m on m.id=p.member_id join public.workspaces w on w.id=p.workspace_id
      where p_booking is null and p_workspace is null and m.user_id=actor and m.status='active' and p.retired_at is null and public.feature_effective(w.id,'sessions')),'[]'),
    'items',coalesce((select jsonb_agg(item order by starts_at,id) from (
      select s.starts_at,s.id,jsonb_build_object('id',s.id,'workspace',s.workspace_id,'name',w.name,'service',v.name,
        'teacher',case when p_workspace is not null or p.public_consent then p.display_name end,
        'service_id',v.id,'level',nullif(btrim(v.level),''),'time_zone',w.timezone,
        'practitioner',case when p_workspace is not null or p.public_consent then p.id end,
        'start',s.starts_at,'end',s.ends_at,'capacity',s.capacity,'price',s.offered_price_minor,'currency',s.currency,
        'left',greatest(0,s.capacity-public.session_places_taken(s.id)),
        'booking',mine.id,'deadline',mine.cancel_deadline,'state',mine.state,
        'public',public.class_open_v1(s),'audience',case when p_workspace is not null then coalesce(l.audience,'off') end) item
      from public.sessions s join public.workspaces w on w.id=s.workspace_id join public.services v on v.id=s.service_id
      join public.session_practitioners p on p.id=s.practitioner_id
      left join public.class_listings l on l.session_id=s.id and l.service_id=s.service_id and l.practitioner_id=s.practitioner_id
      left join lateral (select b.* from public.session_bookings b join public.members m on m.id=b.member_id
        where b.session_id=s.id and b.state in ('booked','held','offered','waiting')
          and (m.user_id=actor or m.id=(select public.class_guest_of(s.workspace_id,actor)))
        limit 1) mine on true
      where (p_booking is null or mine.id=p_booking) and s.state='scheduled' and s.starts_at>now() and v.offered_as='class'
        and (s.workspace_id=p_workspace or (p_workspace is null and (public.class_visible_v1(s)
          or (mine.id is not null and public.feature_effective(s.workspace_id,'sessions')))))
      order by s.starts_at,s.id limit 51 offset greatest(0,p_offset)
    ) q),'[]')) into result;
  return result;
end $function$;
revoke execute on function public.class_feed_v1(uuid, int, uuid) from public, anon;
grant execute on function public.class_feed_v1(uuid, int, uuid) to authenticated;

-- restates 1078
CREATE OR REPLACE FUNCTION public.session_promote_first(p_workspace_id uuid, p_session_id uuid)
 RETURNS uuid
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_rules jsonb;
  v_w public.session_bookings;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  v_rules := public.session_booking_rules(p_workspace_id, v_s.service_id);
  if v_s.state <> 'scheduled'
     or now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'promote_until_minutes')::int)
     or public.session_places_taken(v_s.id) >= v_s.capacity then
    return null;
  end if;
  select * into v_w from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state = 'waiting'
   order by b.waiting_position limit 1 for update;
  if v_w.id is null then
    return null;
  end if;
  begin
    update public.session_bookings
       set state = 'booked', waiting_position = null,
           cancel_deadline = v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int)
     where id = v_w.id;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_entitlement_take(p_workspace_id, v_w.id);
    end if;
  exception when sqlstate 'DKO03' then
    -- nothing pays for this person now: the place is held for them, and they are told
    update public.session_bookings
       set state = 'offered', waiting_position = null,
           offered_until = least(now() + make_interval(mins => (v_rules ->> 'offer_hold_minutes')::int), v_s.starts_at),
           cancel_deadline = v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int)
     where id = v_w.id
    returning * into v_w;
    perform public.session_notice(v_w, 'session_place_offered', v_w.offered_until::text);
  end;
  return v_w.id;
end;
$function$;
revoke execute on function public.session_promote_first(uuid, uuid) from public, anon, authenticated;

-- restates 1236: 1 of 105 lines change
CREATE OR REPLACE FUNCTION public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid, p_may_wait boolean, p_at_door boolean DEFAULT false, p_hold_until timestamp with time zone DEFAULT NULL::timestamp with time zone)
 RETURNS session_bookings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  v_version public.session_rule_versions;
  v_rules jsonb;
  v_live int;
  v_held int;
  v_b public.session_bookings;
begin
  -- the person's lock first, then the session's, in that order for every booking: two bookings of one person (another
  -- session at the same hour, one place too many) are judged one after the other; the session's lock gives its last
  -- place to one person
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  -- a place held for this person: accepting it is paying for it
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id and b.state = 'offered'
   for update;
  if v_b.id is not null then
    if now() > v_b.offered_until then
      perform public.refuse('DKO08', '{"reason": "offer_expired"}'::jsonb, 'the place held for this person has gone');
    end if;
    -- bought rather than paid from what the person holds: the offer becomes a hold until the purchase is settled
    if p_hold_until is not null then
      update public.session_bookings set state = 'held', held_until = p_hold_until, offered_until = null
       where id = v_b.id returning * into v_b;
      return v_b;
    end if;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
  end if;
  if not p_at_door and public.session_join_mode(v_s) = 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
  v_rules := v_version.rules;
  -- the booking window is for bookings made ahead; a person added at the door is judged by the check-in window
  if not p_at_door and now() < v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if not p_at_door and now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'closes_minutes')::int) then
    perform public.refuse('DKO08', '{"reason": "closed"}'::jsonb, 'booking this session is closed');
  end if;
  -- the same person in another session at the same time
  if exists (select 1 from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
              where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
                and o.id <> v_s.id and o.state = 'scheduled'
                and tstzrange(o.starts_at, o.ends_at) && tstzrange(v_s.starts_at, v_s.ends_at)) then
    perform public.refuse('DKO08', '{"reason": "clash"}'::jsonb, 'this person is booked in another session at that time');
  end if;
  if (v_rules ->> 'max_places')::int > 0 then
    select count(*)::int into v_held from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
     where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
       and o.starts_at > now();
    if v_held >= (v_rules ->> 'max_places')::int then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many', 'max', (v_rules ->> 'max_places')::int),
        'this person holds as many places as the business allows');
    end if;
  end if;
  -- a priced session without the session passes would be a debt nobody approved
  if coalesce(v_s.offered_price_minor, 0) > 0 and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb, 'this session is paid for and nothing here pays for it');
  end if;
  -- a person checked in holds their place: once people come in (from the check-in's opening on), they count
  v_live := public.session_places_taken(v_s.id);
  if v_live >= v_s.capacity then
    if not p_may_wait or not (v_rules ->> 'waiting_list')::boolean then
      perform public.refuse('DKO08', '{"reason": "full"}'::jsonb, 'this session is full');
    end if;
    -- waiting consumes nothing
    insert into public.session_bookings (workspace_id, session_id, member_id, state, waiting_position, rule_version)
    values (p_workspace_id, v_s.id, p_member_id, 'waiting',
            coalesce((select max(b.waiting_position) from public.session_bookings b
                       where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state = 'waiting'), 0) + 1,
            v_version.version)
    returning * into v_b;
    return v_b;
  end if;
  -- a held place counts as taken from here on, so the session's lock gives a last place to one hold or one booking
  insert into public.session_bookings (workspace_id, session_id, member_id, state, held_until, rule_version, cancel_deadline)
  values (p_workspace_id, v_s.id, p_member_id, case when p_hold_until is null then 'booked' else 'held' end, p_hold_until,
          v_version.version, v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int))
  returning * into v_b;
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03); a held place is paid by its
  -- purchase once settled
  if coalesce(v_s.offered_price_minor, 0) > 0 and p_hold_until is null then
    perform public.session_entitlement_take(p_workspace_id, v_b.id);
  end if;
  return v_b;
end;
$function$;
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz) from public, anon, authenticated;

-- ── 2. the price of a class ──────────────────────────────────────────────────────────────────────────────────────────
-- The sessions of one service still to come, for the price that follows it.
create index if not exists sessions_service_to_come on public.sessions (workspace_id, service_id, starts_at)
  where state = 'scheduled';

-- The rules of a session read its times, its room, who gives it and what it is of, never its price. Fired for a price
-- alone, they would refuse a new price as soon as one session to come breaks a rule made stricter since (a practitioner
-- who no longer gives the service).
create or replace trigger sessions_rules
  before insert or update of workspace_id, service_id, practitioner_id, room_id, starts_at, ends_at,
                             buffer_before_minutes, buffer_after_minutes, occupied, capacity, state
  on public.sessions
  for each row execute function public.sessions_rules();

-- Gives the class sessions of [p_service_id] that are still to come and booked by nobody the service's price as it stands
-- now, only those of the timetable entry [p_entry_id] when one is named; answers how many changed. Every other session
-- keeps its price.
create or replace function public.session_prices_follow(p_workspace_id uuid, p_service_id uuid, p_entry_id uuid default null)
returns int language plpgsql security definer set search_path = public as $fn$
declare
  v_price bigint;
  v_currency text;
  v_ids uuid[];
  v_count int;
begin
  -- the service's lock before the sessions': two changes of one price, or a change and the timetable, follow each other
  select nullif(s.price_cents, 0), case when s.price_cents > 0 then w.currency_code end into v_price, v_currency
    from public.services s join public.workspaces w on w.id = s.workspace_id
   where s.workspace_id = p_workspace_id and s.id = p_service_id and s.offered_as = 'class'
     for share of s;
  if not found then
    return 0;
  end if;
  -- Each session is locked first, as a booking locks it, and asked for its bookings again in the statement after: a
  -- booking that was under way is seen there and keeps the price it was made at; one that comes later waits and reads
  -- the new price.
  select array_agg(l.id) into v_ids
    from (select s.id from public.sessions s
           where s.workspace_id = p_workspace_id and s.service_id = p_service_id and s.state = 'scheduled'
             and s.starts_at > now() and s.course_series_id is null
             and (p_entry_id is null or s.entry_id = p_entry_id)
             and (s.offered_price_minor, s.currency) is distinct from (v_price, v_currency)
             and not exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled')
           order by s.id
             for update) l;
  -- the session's revision stays: it counts the changes people are told of, and nobody booked these
  update public.sessions s
     set offered_price_minor = v_price, currency = v_currency
   where s.id = any (v_ids)
     and not exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
  get diagnostics v_count = row_count;
  return v_count;
end;
$fn$;
revoke execute on function public.session_prices_follow(uuid, uuid, uuid) from public, anon, authenticated;

-- A new price of a service reaches its sessions at once, whoever writes it and by whichever way.
create or replace function public.sessions_follow_service_price()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  perform public.session_prices_follow(new.workspace_id, new.id);
  return null;
end;
$fn$;
revoke execute on function public.sessions_follow_service_price() from public, anon, authenticated;
-- asked of the row and not of the columns written: another trigger may set the price of a row written for something else
create or replace trigger sessions_follow_service_price
  after update on public.services
  for each row when (old.price_cents is distinct from new.price_cents)
  execute function public.sessions_follow_service_price();

-- restates 1167: 6 of 183 lines change
CREATE OR REPLACE FUNCTION public.session_generate(p_entry_id uuid, p_until date, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_zone text;
  v_today date;
  v_day date;
  v_count int := 0;
  v_cap int;
  v_seen date[] := array[]::date[];
  x public.session_timetable_exceptions;
  v_on date;
  v_at time;
  v_practitioner uuid;
  v_room uuid;
  v_closed boolean;
  w record;
  s public.sessions;
  v_booked boolean;
  v_made int := 0;
  v_changed int := 0;
  v_cancelled int := 0;
  v_affected uuid[] := array[]::uuid[];
  v_moved uuid[] := array[]::uuid[];
  v_called_off uuid[] := array[]::uuid[];
  v_detail text;
  v_start date;
  v_skipped jsonb := '[]'::jsonb;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  -- the service first, then the sessions, as a change of its price takes them: a change under way is waited for and then
  -- read, and one that comes while the sessions are made waits and then finds them
  perform 1 from public.services v where v.workspace_id = e.workspace_id and v.id = e.service_id for share;
  select w0.timezone into v_zone from public.workspaces w0 where w0.id = e.workspace_id;
  v_today := (now() at time zone v_zone)::date;
  if e.course_series_id is not null then
    select cs.occurrences into v_cap from public.session_course_series cs where cs.id = e.course_series_id;
  end if;

  if e.retired_at is null then
    -- the first recurrence date to look at: today for a weekly entry (the past is left as it is), the first day for a course,
    -- whose sessions are counted from it (at most as many as its series holds, so the walk stays short)
    v_start := case when v_cap is null then greatest(e.valid_from, v_today) else e.valid_from end;
    v_day := v_start + ((e.weekday - extract(isodow from v_start)::int + 7) % 7);
    while v_day <= least(coalesce(e.valid_until, p_until), p_until) loop
      v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_day);
      if not v_closed then
        v_count := v_count + 1;
      end if;
      exit when v_cap is not null and v_count > v_cap;
      if v_day >= v_today then
        v_seen := v_seen || v_day;
        select * into x from public.session_timetable_exceptions t
         where t.entry_id = e.id and t.recurrence_date = v_day;
        select * into s from public.sessions t where t.entry_id = e.id and t.recurrence_date = v_day and t.occurrence_index = 0;
        v_booked := s.id is not null and exists (
          select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled');
        v_on := coalesce(x.moved_to_date, v_day);
        v_at := coalesce(x.moved_to_time, e.starts_local);
        if v_on <> v_day then
          v_closed := exists (select 1 from public.closure_days c where c.workspace_id = e.workspace_id and c.day = v_on);
        end if;

        if v_closed or x.kind = 'cancelled' then
          if s.id is not null and s.state = 'scheduled' then
            if v_booked and p_booked = 'keep' then
              v_affected := v_affected || s.id;
            elsif v_booked and p_booked = 'move' then
              raise exception 'a class taken off the timetable cannot move with the people who booked it'
                    using errcode = 'DKO06', detail = 'booked_move_removed', hint = v_day::text;
            else
              -- #3636 cancel: the people booked are let go, paid back and told; the session goes as it would unbooked
              if v_booked then
                perform public.session_booked_call_off(s);
                v_called_off := v_called_off || s.id;
              end if;
              update public.sessions set state = 'cancelled',
                     state_reason = case when v_closed then 'closed' else 'exception' end
               where id = s.id;
              v_cancelled := v_cancelled + 1;
            end if;
          end if;
        else
          v_practitioner := coalesce(x.practitioner_id, e.practitioner_id);
          v_room := coalesce(x.room_id, e.room_id);
          select * into w from public.session_wall_instant(v_on, v_at, v_zone, e.dst_policy);
          begin
            if s.id is null then
              insert into public.sessions (workspace_id, service_id, practitioner_id, room_id, course_series_id, starts_at,
                                           ends_at, buffer_before_minutes, buffer_after_minutes, occupied, capacity, origin,
                                           state, entry_id, recurrence_date, occurrence_index, entry_revision, wall_note)
              values (e.workspace_id, e.service_id, v_practitioner, v_room, e.course_series_id, w.instant,
                      w.instant + make_interval(mins => e.duration_minutes), e.buffer_before_minutes, e.buffer_after_minutes,
                      tstzrange(w.instant, w.instant, '[)'), e.capacity, 'timetable', 'scheduled', e.id, v_day, 0, e.revision,
                      w.note)
              on conflict (entry_id, recurrence_date, occurrence_index) where entry_id is not null do nothing;
              v_made := v_made + 1;
            elsif s.state = 'scheduled' or (s.state = 'cancelled' and s.state_reason in ('closed', 'exception', 'entry_changed'))
            then
              if s.starts_at is distinct from w.instant
                 or s.ends_at is distinct from w.instant + make_interval(mins => e.duration_minutes)
                 or s.practitioner_id is distinct from v_practitioner or s.room_id is distinct from v_room
                 or s.service_id is distinct from e.service_id or s.capacity is distinct from e.capacity
                 or s.buffer_before_minutes is distinct from e.buffer_before_minutes
                 or s.buffer_after_minutes is distinct from e.buffer_after_minutes or s.state <> 'scheduled' then
                if v_booked and p_booked = 'keep' then
                  v_affected := v_affected || s.id;
                else
                  -- #3636 cancel: the people booked are let go first; the session then follows the change without them
                  if v_booked and p_booked = 'cancel' then
                    perform public.session_booked_call_off(s);
                    v_called_off := v_called_off || s.id;
                  end if;
                  update public.sessions
                     set service_id = e.service_id, practitioner_id = v_practitioner, room_id = v_room,
                         starts_at = w.instant, ends_at = w.instant + make_interval(mins => e.duration_minutes),
                         buffer_before_minutes = e.buffer_before_minutes, buffer_after_minutes = e.buffer_after_minutes,
                         capacity = e.capacity, state = 'scheduled', state_reason = null, entry_revision = e.revision,
                         wall_note = w.note, revision = revision + 1
                   where id = s.id
                  returning * into s;
                  -- #3636 move: the people booked keep their place and are told of the session as it now stands
                  if v_booked and p_booked = 'move' then
                    perform public.session_booked_moved(s);
                    v_moved := v_moved || s.id;
                  end if;
                  v_changed := v_changed + 1;
                end if;
              end if;
            end if;
          exception when sqlstate 'DKO15' then
            -- #4690 a booking holds the room's place then: the occurrence is skipped and reported, never double-booked
            get stacked diagnostics v_detail = pg_exception_detail;
            v_skipped := v_skipped || jsonb_build_object('date', v_on, 'reason',
              case when v_detail = 'room_reserved' then 'room_reserved' else 'room_place_booked' end);
          when sqlstate 'DKO02' then
            get stacked diagnostics v_detail = pg_exception_detail;
            raise exception '% is already taken on %', case v_detail when 'room_taken' then 'the room' else 'the practitioner' end,
                  v_on using errcode = 'DKO02', detail = v_detail, hint = v_on::text;
          end;
        end if;
      end if;
      v_day := v_day + 7;
    end loop;
  end if;

  -- the entry's later sessions it no longer makes (retired, shortened, moved to another weekday, a course already whole)
  for s in
    select * from public.sessions t
     where t.entry_id = e.id and t.recurrence_date >= v_today and t.recurrence_date <= p_until
       and t.state = 'scheduled' and not (t.recurrence_date = any (v_seen))
  loop
    if exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state <> 'cancelled') then
      if p_booked = 'keep' then
        v_affected := v_affected || s.id;
        continue;
      elsif p_booked = 'move' then
        raise exception 'a class taken off the timetable cannot move with the people who booked it'
              using errcode = 'DKO06', detail = 'booked_move_removed', hint = s.recurrence_date::text;
      end if;
      perform public.session_booked_call_off(s);
      v_called_off := v_called_off || s.id;
    end if;
    update public.sessions set state = 'cancelled', state_reason = 'entry_changed' where id = s.id;
    v_cancelled := v_cancelled + 1;
  end loop;

  -- the sessions made, changed or freed above cost what the service costs now; a price alone is not told as a change
  perform public.session_prices_follow(e.workspace_id, e.service_id, e.id);

  return jsonb_build_object('made', v_made, 'changed', v_changed, 'cancelled', v_cancelled,
                            'affected', to_jsonb(v_affected), 'skipped', v_skipped,
                            'moved', to_jsonb(v_moved), 'called_off', to_jsonb(v_called_off));
end;
$function$;
revoke execute on function public.session_generate(uuid, date, text) from public, anon, authenticated;

-- ── 3. the sessions already there ────────────────────────────────────────────────────────────────────────────────────
-- Service by service through the same function, so that the rule is written once.
do $step$
declare
  r record;
  v_priced int := 0;
  v_kept int;
begin
  for r in select s.workspace_id, s.id from public.services s
            where s.offered_as = 'class' and s.price_cents > 0
            order by s.id
  loop
    v_priced := v_priced + public.session_prices_follow(r.workspace_id, r.id);
  end loop;
  select count(*)::int into v_kept
    from public.sessions s join public.services v on v.workspace_id = s.workspace_id and v.id = s.service_id
   where v.offered_as = 'class' and v.price_cents > 0 and s.state = 'scheduled' and s.starts_at > now()
     and s.course_series_id is null and s.offered_price_minor is null;
  raise notice 'class sessions still to come: % priced, % booked before and left without a price', v_priced, v_kept;
end $step$;

select public.set_deskilo_schema_version(1293);
