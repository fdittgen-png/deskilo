-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.session_book_for_client_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid DEFAULT NULL::uuid, p_client jsonb DEFAULT NULL::jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    'person', (select public.session_person_name(m)
                 from public.members m where m.id = v_member and public.session_bookable(p_workspace_id, m.id)),
    'check_in_open', public.business_now(p_workspace_id) >= public.session_check_in_opens_at(p_workspace_id, v_s.starts_at, 'roster'),
    'replayed', false));
end;
$function$
