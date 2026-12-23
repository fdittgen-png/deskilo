-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_place_settle_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_how text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_paid jsonb;
  v_kind text;
  v_before boolean;
  v_invoice uuid;
  v_e public.session_enrolments;
begin
  -- the rights before any replay: a person who lost them learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageBilling') or public.has_permission(p_workspace_id, 'manageServices'))
     or (p_how = 'invoice' and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'settling this place is not allowed');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or coalesce(p_how, '') not in ('pass', 'invoice') or v_b.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such place, or no such way to settle it');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'place_settle',
                                         md5(concat_ws('|', auth.uid(), p_booking_id, p_how)));
  if v_done is not null then
    return v_done;
  end if;
  -- the order a booking and a cancellation take: the person, the session, the place, the enrolment
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  perform 1 from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  -- read again under the locks: the person may have booked the course of this session meanwhile
  select * into v_b from public.session_bookings b where b.id = v_b.id for update;
  select * into v_e from public.session_enrolments e
   where e.workspace_id = p_workspace_id and e.id = v_b.enrolment_id and e.price_minor is not null for update;
  if v_e.id is not null then
    -- a place of a course: the course is owed and settled as one thing, from whichever of its sessions the desk opens
    if p_how = 'pass' then
      perform public.refuse('DKO14', jsonb_build_object('reason', 'course_no_pass', 'course',
        (select c.title from public.session_course_series c where c.id = v_e.course_series_id)), 'a course is settled by an invoice');
    end if;
    v_paid := public.session_enrolment_paid_by(v_e.id);
    v_before := v_paid is not null;
    if not v_before then
      if public.session_enrolment_open_minor(v_e.id) is null then
        perform public.refuse('DKO14', '{"reason": "nothing_open"}'::jsonb, 'this course owes nothing');
      end if;
      v_invoice := public.session_enrolment_invoice(p_workspace_id, p_request_id, v_e.id);
      update public.session_enrolments set paid_kind = 'invoice', paid_ref = v_invoice where id = v_e.id;
      v_paid := public.session_enrolment_paid_by(v_e.id);
    end if;
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'enrolment_id', v_e.id, 'paid_by', v_paid, 'replayed', v_before));
  end if;
  v_paid := public.session_place_paid_by(v_b.id);
  v_kind := v_paid ->> 'kind';
  v_before := v_paid is not null;
  if v_kind = 'purchase' then
    perform public.refuse('DKO14', '{"reason": "purchase_running"}'::jsonb, 'this place is being paid online');
  end if;
  if v_before and (v_kind = 'invoice') <> (p_how = 'invoice') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'settled', 'paid_by', v_kind), 'this place is settled already');
  end if;
  if not v_before then
    if public.session_place_open_minor(v_b.id) is null then
      perform public.refuse('DKO14', '{"reason": "nothing_open"}'::jsonb, 'this place owes nothing');
    end if;
    if p_how = 'invoice' then
      v_invoice := public.session_place_invoice(p_workspace_id, p_request_id, v_b.id);
      update public.session_bookings set paid_kind = 'invoice', paid_ref = v_invoice where id = v_b.id;
    elsif public.feature_effective(p_workspace_id, 'sessionPasses') then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    else
      perform public.refuse('DKN01', null, 'the session passes are off');
    end if;
    v_paid := public.session_place_paid_by(v_b.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'paid_by', v_paid, 'replayed', v_before));
end;
$function$
