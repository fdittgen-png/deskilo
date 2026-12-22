-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two service-only cores and two assistant operations; the app's two commands keep their parameters, their refusals and
--  their answers, so an app of the last release sends and withdraws as before)
--
-- A person's assistant sends and withdraws that person's request to join a class.
--   * What sending and withdrawing do is moved, unchanged, into session_join_request_send_core and
--     session_join_request_withdraw_core. Nobody signed in can call them: the app's commands reach them after
--     session_may_act_for, which keeps refusing every assistant's token, and the assistant's operations after
--     mcp_authorize, which binds the call to one person.
--   * request_to_join_session and withdraw_join_request act for the person of the connection only (c.member_id, never an
--     argument), under the right the app asks of a person booking for themself. Like the booking of a session they need
--     no confirmation in the app: a request holds no place and is withdrawn as easily as it is sent.
--   * An assistant never decides: there is no operation for it, and session_join_request_decide_v1 refuses its token.
--   * A request id sent again answers the same, from the assistant's own record and from session_requests beneath it.
-- Refusals: the app's own (DKO08, DKO09, DKO10), named by their reason.

-- ── 1. sending ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- Sends the request of a person the caller was already allowed to act for. Never callable by anyone signed in.
create or replace function public.session_join_request_send_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
  p_course_series_id uuid, p_member_id uuid, p_message text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_probe public.session_join_requests;
  v_s public.sessions;
  v_close int := (public.setting_value(p_workspace_id, 'sessions.request_close_hours') #>> '{}')::int;
  v_max int := (public.setting_value(p_workspace_id, 'sessions.request_message_max') #>> '{}')::int;
  v_message text := nullif(btrim(p_message), '');
  v_r public.session_join_requests;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_request',
    md5(concat_ws('|', auth.uid(), p_session_id, p_course_series_id, p_member_id, v_message)));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock, then the sessions, as every booking command takes them
  v_probe.workspace_id := p_workspace_id;
  v_probe.session_id := p_session_id;
  v_probe.course_series_id := p_course_series_id;
  v_probe.member_id := p_member_id;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || p_member_id::text, 0));
  perform 1 from public.sessions s
   where s.id in (select x.id from public.session_join_request_sessions(v_probe) x)
   order by s.starts_at, s.id for update;
  select * into v_s from public.session_join_request_sessions(v_probe) limit 1;
  if v_s.id is null or v_s.state <> 'scheduled' then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this session cannot be booked');
  end if;
  if public.session_join_mode(v_s) <> 'request' then
    perform public.refuse('DKO08', '{"reason": "request_direct"}'::jsonb, 'This class is booked directly — book a place');
  end if;
  if now() >= v_s.starts_at - make_interval(hours => v_close) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'requests_closed', 'hours', v_close),
      format('Requests close %s hours before the start', v_close));
  end if;
  if exists (select 1 from public.session_bookings b
              where b.workspace_id = p_workspace_id and b.member_id = p_member_id and b.state <> 'cancelled'
                and b.session_id in (select x.id from public.session_join_request_sessions(v_probe) x)) then
    perform public.refuse('DKO08', '{"reason": "already_booked"}'::jsonb, 'this person already has a place in this class');
  end if;
  if exists (select 1 from public.session_join_requests r
              where r.workspace_id = p_workspace_id and r.member_id = p_member_id and r.state = 'requested'
                and (r.session_id = p_session_id or r.course_series_id = p_course_series_id)) then
    perform public.refuse('DKO08', '{"reason": "request_waiting"}'::jsonb, 'Your request is already waiting');
  end if;
  if char_length(v_message) > v_max then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'message_too_long', 'max', v_max),
      'the message is too long');
  end if;
  insert into public.session_join_requests (workspace_id, session_id, course_series_id, member_id, requested_by, message,
                                            lapses_at)
  values (p_workspace_id, p_session_id, p_course_series_id, p_member_id, (select m.id from public.members m
            where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'), v_message,
          v_s.starts_at - make_interval(hours => v_close))
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'lapses_at', v_r.lapses_at, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_join_request_send_core(uuid, uuid, uuid, uuid, uuid, text)
  from public, anon, authenticated;

-- restates 1257
create or replace function public.session_join_request_send_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_session_id uuid,
  p_course_series_id uuid default null,
  p_member_id uuid default null,
  p_message text default null
)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_member uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions')
     or not public.feature_effective(p_workspace_id, 'sessionRequests') then
    perform public.refuse('DKN01', null, 'the class requests are off');
  end if;
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  v_member := coalesce(p_member_id, v_me);
  if p_request_id is null or (p_session_id is null) = (p_course_series_id is null) or v_member is null
     or not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to send a request for this person');
  end if;
  return public.session_join_request_send_core(p_workspace_id, p_request_id, p_session_id, p_course_series_id, v_member,
                                               p_message);
end;
$fn$;
revoke execute on function public.session_join_request_send_v1(uuid, uuid, uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_join_request_send_v1(uuid, uuid, uuid, uuid, uuid, text) to authenticated;

-- ── 2. withdrawing ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Withdraws a waiting request of a person the caller was already allowed to act for. Never callable by anyone signed in.
create or replace function public.session_join_request_withdraw_core(p_workspace_id uuid, p_request_id uuid,
  p_join_request_id uuid, p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_r public.session_join_requests;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'join_withdraw',
    md5(concat_ws('|', auth.uid(), p_join_request_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_r from public.session_join_requests r
   where r.workspace_id = p_workspace_id and r.id = p_join_request_id and r.member_id = p_member_id;
  if v_r.id is null then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such request');
  end if;
  v_r := public.session_join_request_lock(v_r);
  if v_r.state <> 'requested' then
    perform public.refuse('DKO09', jsonb_build_object('reason', 'request_decided', 'state', v_r.state),
      'this request was already answered or withdrawn');
  end if;
  update public.session_join_requests
     set state = 'withdrawn', decided_at = now(),
         decided_by = (select m.id from public.members m
                        where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active')
   where id = v_r.id
  returning * into v_r;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('join_request_id', v_r.id,
    'state', v_r.state, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_join_request_withdraw_core(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1257
create or replace function public.session_join_request_withdraw_v1(p_workspace_id uuid, p_request_id uuid,
                                                                   p_join_request_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_join_requests;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_r from public.session_join_requests r where r.workspace_id = p_workspace_id and r.id = p_join_request_id;
  if p_request_id is null or v_r.id is null or not public.session_may_act_for(p_workspace_id, v_r.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such request');
  end if;
  return public.session_join_request_withdraw_core(p_workspace_id, p_request_id, p_join_request_id, v_r.member_id);
end;
$fn$;
revoke execute on function public.session_join_request_withdraw_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_join_request_withdraw_v1(uuid, uuid, uuid) to authenticated;

-- ── 3. the assistant's operations ──────────────────────────────────────────────────────────────────────────────────
-- The assistant sends the connected person's request to join one class.
create or replace function public.mcp_op_request_to_join_session(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_state text;
  v_detail text;
  v_refused jsonb;
begin
  if not public.feature_effective(c.workspace_id, 'sessions')
     or not public.feature_effective(c.workspace_id, 'sessionRequests') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- the contract names no member; a caller that names another person is refused, not answered with the person's own request
  if p_args ->> 'member_id' <> c.member_id::text then
    return public.mcp_session_refused('DKO08', '{"reason": "not_allowed"}');
  end if;
  begin
    return public.mcp_outcome('completed', public.session_join_request_send_core(c.workspace_id, c.request_id, v_session,
      null, c.member_id, p_args ->> 'message'));
  exception when sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    v_refused := public.mcp_session_refused(v_state, v_detail);
    -- the app says how long before the start requests close, so the assistant can say it too
    if v_refused #>> '{data,reason}' = 'requests_closed' then
      v_refused := jsonb_set(v_refused, '{data,hours}', v_detail::jsonb -> 'hours');
    end if;
    return v_refused;
  end;
end;
$fn$;
revoke execute on function public.mcp_op_request_to_join_session(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- The assistant withdraws the connected person's request to join one class. The class names the request, since the
-- assistant reads classes and not requests: the waiting one, else the latest, whose refusal says it was answered.
create or replace function public.mcp_op_withdraw_join_request(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_join_request uuid;
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions')
     or not public.feature_effective(c.workspace_id, 'sessionRequests') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  -- the connected person's own request only: another person's is not found, as in the app
  select r.id into v_join_request from public.session_join_requests r
   where r.workspace_id = c.workspace_id and r.session_id = v_session and r.member_id = c.member_id
   order by r.state = 'requested' desc, r.created_datetime desc, r.id limit 1;
  if v_join_request is null or p_args ->> 'member_id' <> c.member_id::text then
    return public.mcp_session_refused('DKO09', '{"reason": "unknown"}');
  end if;
  begin
    return public.mcp_outcome('completed',
      public.session_join_request_withdraw_core(c.workspace_id, c.request_id, v_join_request, c.member_id));
  exception when sqlstate 'DKO09' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_withdraw_join_request(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- ── 4. the catalogue ───────────────────────────────────────────────────────────────────────────────────────────────
-- the two operations on a request to join (dart run tool/build_mcp_contract.dart)
-- restates 1228
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]},"book_appointment":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","duration_minutes","ends_at","expires_at","held_until","next","practitioner_id","reason","replayed","service","service_id","services","starts_at","state","unchanged"],"optional":[]},"list_roster_sessions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["attended","booked","capacity","confirmation_id","ends_at","expires_at","items","reason","room","service","session_id","starts_at","state","unchanged"],"optional":[]},"get_session_roster":{"rpc":null,"dispatch":true,"authority":"permission","permission":"viewRoster","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["booking_id","capacity","checked_in_at","checked_in_via","closes_at","confirmation_id","ends_at","expires_at","member_id","places","reason","room","service","session_id","starts_at","state","unchanged"],"optional":["name"]},"check_in_participant":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"mark_not_come":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","reason","replayed","state","unchanged"],"optional":[]},"add_walk_in":{"rpc":null,"dispatch":true,"authority":"permission","permission":"checkInSessions","features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","checked_in_at","confirmation_id","expires_at","member_id","reason","replayed","state","unchanged"],"optional":["name"]},"find_clients":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","items","last_with_me","member_id","reason","unchanged"],"optional":["name"]},"book_appointment_for_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessionAppointments"],"scope":"workspace","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","held_until","member_id","next","reason","replayed","starts_at","state","unchanged"],"optional":["name"]},"create_client":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess","sessions"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","member_id","reason","unchanged"],"optional":["name"]},"request_to_join_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","hours","join_request_id","lapses_at","reason","replayed","state","unchanged"],"optional":[]},"withdraw_join_request":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionRequests"],"scope":"own","mutation":"write","confirmation":"none","output":["confirmation_id","expires_at","join_request_id","reason","replayed","state","unchanged"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

select public.set_deskilo_schema_version(1261);
