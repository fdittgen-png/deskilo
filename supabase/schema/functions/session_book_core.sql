-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid, p_may_wait boolean, p_at_door boolean DEFAULT false, p_hold_until timestamp with time zone DEFAULT NULL::timestamp with time zone, p_may_owe boolean DEFAULT false)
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
  v_with_course boolean;
begin
  -- the person's lock first, then the session's, in that order for every booking: two bookings of one person (another
  -- session at the same hour, one place too many) are judged one after the other; the session's lock gives its last
  -- place to one person
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id for update;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  -- the course this session belongs to is being booked in this transaction, and has judged what concerns it as a whole
  v_with_course := v_s.course_series_id is not null
    and v_s.course_series_id::text = coalesce(current_setting('deskilo.session_course_enrolling', true), '');
  -- a place held for this person: accepting it is paying for it
  select * into v_b from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.member_id = p_member_id and b.state = 'offered'
   for update;
  if v_b.id is not null then
    if public.business_now(p_workspace_id) > v_b.offered_until then
      perform public.refuse('DKO08', '{"reason": "offer_expired"}'::jsonb, 'the place held for this person has gone');
    end if;
    -- bought rather than paid from what the person holds: the offer becomes a hold until the purchase is settled
    if p_hold_until is not null then
      update public.session_bookings set state = 'held', held_until = p_hold_until, offered_until = null
       where id = v_b.id returning * into v_b;
      return v_b;
    end if;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
  end if;
  -- it left its course with people in it, who owe nothing more: its price comes when the last of them has gone
  if v_s.left_course_booked and v_s.course_series_id is null and v_s.offered_price_minor is null
     and exists (select 1 from public.services sv where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id
                                                    and sv.offered_as = 'class' and sv.price_cents > 0) then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session has no price yet');
  end if;
  -- a session of a course is booked with its course: whoever books for others and the door may book it alone, and an accepted
  -- request may. A course joined on request answers below with the way in, which is the request.
  if v_s.course_series_id is not null and not p_at_door and not v_with_course
     and public.session_join_mode(v_s) is distinct from 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'course_only', 'course_series_id', v_s.course_series_id,
      'course', (select c.title from public.session_course_series c where c.id = v_s.course_series_id)),
      'this session is booked with its course');
  end if;
  if not p_at_door and public.session_join_mode(v_s) = 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  v_version := public.session_rule_version(p_workspace_id, v_s.service_id);
  v_rules := v_version.rules;
  -- the booking window is for bookings made ahead; a person added at the door is judged by the check-in window, and a course
  -- by the window of its first session to come
  if not p_at_door and not v_with_course and public.business_now(p_workspace_id) < v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if not p_at_door and not v_with_course and public.business_now(p_workspace_id) >= v_s.starts_at - make_interval(mins => (v_rules ->> 'closes_minutes')::int) then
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
    -- a course is one place, however many sessions it has; its own sessions do not count while it is booked
    select count(distinct coalesce(b.enrolment_id, b.id))::int into v_held from public.session_bookings b join public.sessions o on o.workspace_id = b.workspace_id and o.id = b.session_id
     where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state in ('booked', 'held', 'offered')
       and o.starts_at > public.business_now(p_workspace_id)
       and (not v_with_course or o.course_series_id is distinct from v_s.course_series_id);
    if v_held >= (v_rules ->> 'max_places')::int then
      perform public.refuse('DKO08', jsonb_build_object('reason', 'too_many', 'max', (v_rules ->> 'max_places')::int),
        'this person holds as many places as the business allows');
    end if;
  end if;
  -- a priced session without the session passes would be a debt nobody approved, unless the desk or the door books it
  if coalesce(v_s.offered_price_minor, 0) > 0 and not p_may_owe and not v_with_course
     and not public.feature_effective(p_workspace_id, 'sessionPasses') then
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
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03), or leaves the place open when
  -- the desk or the door books it; a held place is paid by its purchase once settled, a place of a course by the course
  if coalesce(v_s.offered_price_minor, 0) > 0 and p_hold_until is null and not v_with_course then
    perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
  end if;
  return v_b;
end;
$function$
