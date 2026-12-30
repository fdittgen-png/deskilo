-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_course_enrol_core(p_workspace_id uuid, p_course_series_id uuid, p_member_id uuid, p_agreed_minor bigint)
 RETURNS session_enrolments
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_c public.session_course_series;
  v_price bigint;
  v_currency text;
  v_ids uuid[];
  v_id uuid;
  v_first public.sessions;
  v_s public.sessions;
  v_version public.session_rule_versions;
  v_b public.session_bookings;
  v_e public.session_enrolments;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  select * into v_c from public.session_course_series c where c.workspace_id = p_workspace_id and c.id = p_course_series_id;
  -- all sessions first, in one order: two enrolments into one course wait for each other at its first session
  select array_agg(l.id order by l.starts_at, l.id) into v_ids
    from (select s.id, s.starts_at from public.sessions s
           where s.workspace_id = p_workspace_id and s.course_series_id = v_c.id and s.state = 'scheduled' and s.starts_at > public.business_now(p_workspace_id)
           order by s.starts_at, s.id for update) l;
  if v_ids is null then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this course has no session to book');
  end if;
  if exists (select 1 from public.session_enrolments e
              where e.workspace_id = p_workspace_id and e.course_series_id = v_c.id and e.member_id = p_member_id
                and public.session_enrolment_holds(e)) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this course');
  end if;
  if coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id)
     and exists (select 1 from public.sessions s where s.id = any (v_ids) and public.session_join_mode(s) = 'request') then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
  end if;
  select coalesce(v_c.price_minor, sv.price_cents, 0), w.currency_code into v_price, v_currency
    from public.services sv join public.workspaces w on w.id = sv.workspace_id
   where sv.workspace_id = p_workspace_id and sv.id = v_c.service_id;
  if p_agreed_minor <> v_price then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'price_changed', 'price_minor', v_price, 'currency', v_currency),
      'the price of this course has changed');
  end if;
  -- the booking window is that of the first session to come: judged on each, a long course could never be booked
  select * into v_first from public.sessions s where s.id = v_ids[1];
  v_version := public.session_rule_version(p_workspace_id, v_c.service_id);
  if public.business_now(p_workspace_id) < v_first.starts_at - make_interval(days => (v_version.rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_first.starts_at - make_interval(days => (v_version.rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if public.business_now(p_workspace_id) >= v_first.starts_at - make_interval(mins => (v_version.rules ->> 'closes_minutes')::int) then
    perform public.refuse('DKO08', '{"reason": "closed"}'::jsonb, 'booking this course is closed');
  end if;
  -- an enrolment with no place left holds nothing and ends here
  update public.session_enrolments e set state = 'cancelled', cancelled_at = public.business_now(p_workspace_id), cancelled_late = false, price_kept = false
   where e.workspace_id = p_workspace_id and e.course_series_id = v_c.id and e.member_id = p_member_id and e.state = 'active';
  insert into public.session_enrolments (workspace_id, course_series_id, member_id, price_minor, currency, rule_version,
                                         first_starts_at, cancel_deadline)
  values (p_workspace_id, v_c.id, p_member_id,
          greatest(v_price - public.session_course_deduct_minor(p_workspace_id, v_c.id, p_member_id, v_currency), 0), v_currency,
          v_version.version, v_first.starts_at,
          v_first.starts_at - make_interval(hours => (v_version.rules ->> 'cancel_hours')::int))
  returning * into v_e;
  -- the booking core leaves to the course what concerns it as a whole, until the loop is through
  perform set_config('deskilo.session_course_enrolling', v_c.id::text, true);
  foreach v_id in array v_ids loop
    select * into v_b from public.session_bookings b
     where b.workspace_id = p_workspace_id and b.session_id = v_id and b.member_id = p_member_id and b.state <> 'cancelled'
     for update;
    if v_b.state = 'held' then
      perform public.refuse('DKO08', '{"reason": "purchase_running"}'::jsonb, 'a place in this course is being paid online');
    end if;
    if v_b.id is null or v_b.state = 'waiting' then
      select * into v_s from public.sessions s where s.id = v_id;
      if public.session_places_taken(v_id) >= v_s.capacity then
        perform public.refuse('DKO08', jsonb_build_object('reason', 'full', 'starts_at', v_s.starts_at), 'a session of this course is full');
      end if;
      -- waiting is given up for the place that is free
      if v_b.id is not null then
        update public.session_bookings
           set state = 'cancelled', waiting_position = null, cancelled_at = public.business_now(p_workspace_id), cancelled_late = false, cancelled_side = 'person'
         where id = v_b.id;
      end if;
      v_b := public.session_book_core(p_workspace_id, v_id, p_member_id, false);
    elsif v_b.state = 'offered' then
      if public.business_now(p_workspace_id) > v_b.offered_until then
        perform public.refuse('DKO08', jsonb_build_object('reason', 'offer_expired', 'starts_at',
          (select s.starts_at from public.sessions s where s.id = v_id)), 'the place held for this person has gone');
      end if;
      update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id;
    elsif v_b.paid_kind = 'session_entitlement' then
      perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
    end if;
    -- a place whose invoice an earlier enrolment keeps stays with that enrolment
    update public.session_bookings set enrolment_id = v_e.id where id = v_b.id and not public.session_course_keeps_invoice(v_b.id);
  end loop;
  perform set_config('deskilo.session_course_enrolling', '', true);
  return v_e;
end;
$function$
