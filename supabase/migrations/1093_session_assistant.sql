-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (five more assistant operations; the app's booking, cancelling and counting commands keep their parameters and answers)
--
-- #3641 (studio S12, PR 3): a person's assistant does with sessions what the person may do in the app, for that person
-- only. It lists the scheduled sessions with their places, books one (or joins its waiting list), cancels the person's
-- own booking, and lists the person's bookings and passes. The app's session commands refuse an assistant's token
-- (their own rule asks for a native one), so each operation is its own definer function: it acts for the calling
-- member alone, asks the same right the app asks for oneself, and runs the same core as the app. The core of booking,
-- of cancelling and of counting places is split out of the app's three commands, which now call it after their own
-- checks, unchanged in what they answer. A session refusal (DKO03, DKO08, DKO09, DKO10) is the assistant's refusal
-- with the same reason.

-- ── the cores the app and the assistant share ──────────────────────────
create or replace function public.session_book_once_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
                                                         p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), p_session_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_b := public.session_book_core(p_workspace_id, p_session_id, p_member_id, true);
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id, 'state', v_b.state,
    'waiting_position', v_b.waiting_position, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'paid_ref', v_b.paid_ref, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_book_once_core(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1078
create or replace function public.book_session_once(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
                                                    p_member_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_session_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  return public.session_book_once_core(p_workspace_id, p_request_id, p_session_id, p_member_id);
end;
$fn$;
revoke execute on function public.book_session_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.book_session_once(uuid, uuid, uuid, uuid) to authenticated;

create or replace function public.session_cancel_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_rules jsonb;
  v_late boolean;
  v_me uuid;
  v_promoted uuid;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel', md5(concat_ws('|', auth.uid(), p_booking_id)));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_b.state = 'cancelled' then
    return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
      'state', 'cancelled', 'late', v_b.cancelled_late, 'replayed', false));
  end if;
  select r.rules into v_rules from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
  v_late := v_b.state = 'booked' and v_b.cancel_deadline is not null and now() > v_b.cancel_deadline;
  select m.id into v_me from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid();
  update public.session_bookings
     set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
         cancelled_at = now(), cancelled_by = v_me, cancelled_late = v_late
   where id = v_b.id;
  if not v_late or coalesce(v_rules ->> 'late_cost', 'credit') = 'nothing' then
    perform public.session_entitlement_give_back(p_workspace_id, v_b.id);
  end if;
  if v_b.state in ('booked', 'held', 'offered') then
    v_promoted := public.session_promote_first(p_workspace_id, v_s.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', 'cancelled', 'late', v_late, 'promoted', v_promoted, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_cancel_core(uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1078
create or replace function public.cancel_session_booking(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select b.member_id into v_member from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or v_member is null or not public.session_may_act_for(p_workspace_id, v_member) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_cancel_core(p_workspace_id, p_request_id, p_booking_id);
end;
$fn$;
revoke execute on function public.cancel_session_booking(uuid, uuid, uuid) from public, anon;
grant execute on function public.cancel_session_booking(uuid, uuid, uuid) to authenticated;

create or replace function public.session_places_core(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table(session_id uuid, taken int, waiting int)
language sql stable security definer set search_path = public as $fn$
  select s.id,
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state in ('booked', 'held', 'offered')),
         (select count(*)::int from public.session_bookings b where b.session_id = s.id and b.state = 'waiting')
    from public.sessions s
   where s.workspace_id = p_workspace_id and s.state = 'scheduled'
     and s.starts_at >= p_from and s.starts_at < p_to and p_to - p_from <= make_interval(days => 62)
$fn$;
revoke execute on function public.session_places_core(uuid, timestamptz, timestamptz) from public, anon, authenticated;

-- restates 1080
create or replace function public.session_places_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz)
returns table(session_id uuid, taken int, waiting int)
language sql stable security definer set search_path = public as $fn$
  select p.session_id, p.taken, p.waiting
    from public.session_places_core(p_workspace_id, p_from, p_to) p
   where public.feature_effective(p_workspace_id, 'sessions')
     and not public.mcp_is_delegated()
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.user_id = auth.uid()
                                                   and m.status = 'active')
$fn$;
revoke execute on function public.session_places_v1(uuid, timestamptz, timestamptz) from public, anon;
grant execute on function public.session_places_v1(uuid, timestamptz, timestamptz) to authenticated;

-- ── the assistant's operations ─────────────────────────────────────────
-- A session refusal, as the assistant's: the reason the core named, else its code.
create or replace function public.mcp_session_refused(p_state text, p_detail text)
returns jsonb language plpgsql immutable set search_path = public as $fn$
declare
  v_reason text;
begin
  begin
    v_reason := nullif(p_detail, '')::jsonb ->> 'reason';
  exception when invalid_text_representation then
    v_reason := null;
  end;
  return public.mcp_outcome('conflict', jsonb_build_object('reason', coalesce(v_reason, p_state)), 'refused');
end;
$fn$;
revoke execute on function public.mcp_session_refused(text, text) from public, anon, authenticated;

-- The right the app asks of a person booking for themself.
create or replace function public.mcp_session_may_book(c public.mcp_call_context)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.has_permission(c.workspace_id, 'makeReservations')
      or public.has_permission(c.workspace_id, 'manageReservations')
      or public.has_permission(c.workspace_id, 'manageServices')
$fn$;
revoke execute on function public.mcp_session_may_book(public.mcp_call_context) from public, anon, authenticated;

-- The window of a list: from before to, at most mcp.read_range_days long.
create or replace function public.mcp_session_window(p_args jsonb)
returns tstzrange language plpgsql stable set search_path = public as $fn$
declare
  v_from timestamptz := public.mcp_time_arg(p_args, 'from');
  v_to timestamptz := public.mcp_time_arg(p_args, 'to');
begin
  if v_to <= v_from
     or v_to - v_from > make_interval(days => (public.setting_value(null, 'mcp.read_range_days') #>> '{}')::int) then
    return null;
  end if;
  return tstzrange(v_from, v_to);
end;
$fn$;
revoke execute on function public.mcp_session_window(jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_list_sessions(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_window tstzrange := public.mcp_session_window(p_args);
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if v_window is null then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'session_id', s.id, 'service', v.name, 'starts_at', s.starts_at, 'ends_at', s.ends_at,
             'capacity', s.capacity, 'taken', p.taken, 'waiting', p.waiting) order by s.starts_at, s.id), '[]'::jsonb)
      from public.session_places_core(c.workspace_id, lower(v_window), upper(v_window)) p
      join public.sessions s on s.id = p.session_id
      left join public.services v on v.id = s.service_id)));
end;
$fn$;
revoke execute on function public.mcp_op_list_sessions(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_book_session(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_session uuid := public.mcp_uuid_arg(p_args, 'session_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed',
      public.session_book_once_core(c.workspace_id, c.request_id, v_session, c.member_id));
  exception when sqlstate 'DKO03' or sqlstate 'DKO08' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_book_session(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_cancel_session_booking(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_booking uuid := public.mcp_uuid_arg(p_args, 'booking_id');
  v_state text;
  v_detail text;
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  -- the person's own booking only: another person's is not found, as in the app
  if not exists (select 1 from public.session_bookings b
                  where b.workspace_id = c.workspace_id and b.id = v_booking and b.member_id = c.member_id) then
    return public.mcp_session_refused('DKO09', '{"reason": "unknown"}');
  end if;
  if not public.mcp_session_may_book(c) then
    return public.mcp_outcome('denied', null, 'forbidden');
  end if;
  begin
    return public.mcp_outcome('completed', public.session_cancel_core(c.workspace_id, c.request_id, v_booking));
  exception when sqlstate 'DKO09' or sqlstate 'DKO10' then
    get stacked diagnostics v_state = returned_sqlstate, v_detail = pg_exception_detail;
    return public.mcp_session_refused(v_state, v_detail);
  end;
end;
$fn$;
revoke execute on function public.mcp_op_cancel_session_booking(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_list_my_session_bookings(c public.mcp_call_context, p_args jsonb)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_window tstzrange := public.mcp_session_window(p_args);
begin
  if not public.feature_effective(c.workspace_id, 'sessions') then
    return public.mcp_outcome('denied', null, 'not_exposed');
  end if;
  if v_window is null then
    return public.mcp_outcome('validation_error', null, 'invalid_arguments');
  end if;
  return public.mcp_outcome('completed', jsonb_build_object('items', (
    select coalesce(jsonb_agg(jsonb_build_object(
             'booking_id', x.id, 'session_id', x.session_id, 'service', x.name, 'starts_at', x.starts_at,
             'ends_at', x.ends_at, 'state', x.state, 'waiting_position', x.waiting_position,
             'cancel_deadline', x.cancel_deadline) order by x.starts_at, x.id), '[]'::jsonb)
      from (select b.id, b.session_id, v.name, s.starts_at, s.ends_at, b.state, b.waiting_position, b.cancel_deadline
              from public.session_bookings b
              join public.sessions s on s.id = b.session_id
              left join public.services v on v.id = s.service_id
             where b.workspace_id = c.workspace_id and b.member_id = c.member_id
               and s.starts_at <@ v_window
             order by s.starts_at, b.id limit 100) x)));
end;
$fn$;
revoke execute on function public.mcp_op_list_my_session_bookings(public.mcp_call_context, jsonb) from public, anon, authenticated;

create or replace function public.mcp_op_list_my_session_holdings(c public.mcp_call_context, p_args jsonb)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select case when not public.feature_effective(c.workspace_id, 'sessionPasses')
              then public.mcp_outcome('denied', null, 'not_exposed') else
         public.mcp_outcome('completed', jsonb_build_object('items', coalesce((
    select jsonb_agg(h order by h->>'valid_from' desc, h->>'holding_id')
      from (select jsonb_build_object('holding_id', e.id, 'kind', e.product ->> 'kind', 'product', e.product ->> 'name',
                     'sessions_left', e.sessions_left, 'valid_from', e.valid_from, 'valid_until', e.valid_until,
                     'state', e.state) as h
              from public.session_entitlements e
             where e.workspace_id = c.workspace_id and e.member_id = c.member_id
            union all
            select jsonb_build_object('holding_id', u.id, 'kind', 'subscription', 'product', u.product ->> 'name',
                     'sessions_left', null, 'valid_from', u.start_date, 'valid_until', u.end_date, 'state', u.state)
              from public.session_subscriptions u
             where u.workspace_id = c.workspace_id and u.member_id = c.member_id) q), '[]'::jsonb))) end
$fn$;
revoke execute on function public.mcp_op_list_my_session_holdings(public.mcp_call_context, jsonb) from public, anon, authenticated;

-- ── the catalogue ──────────────────────────────────────────────────────
-- GENERATED by renderMcpCatalogueSql from contracts/mcp/operations.json.
-- restates 0816
create or replace function public.mcp_operation_catalogue()
returns jsonb
language sql
immutable
set search_path = public
as $catalogue$
  select $json${"version":1,"operations":{"list_workspaces":{"rpc":null,"dispatch":false,"authority":"self","permission":null,"features":[],"scope":"discovery","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","operations","reason","unchanged","workspace_id"],"optional":["name"]},"get_capabilities":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["afternoon","booking_periods","confirmation_id","currency","eligible_until","expires_at","from","full_day","granularity","half_boundary","morning","open_weekdays","opening_hours","operation","operations","reason","refused","target_ceiling","time_zone","to","unchanged","work_end","work_start"],"optional":[]},"get_availability":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","free","items","kind","label","level_id","next_cursor","not_checked","observed_at","office_id","reason","seat_id","starts_at","unchanged","window"],"optional":["name"]},"list_my_reservations":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","desk_id","ends_at","expires_at","items","label","level_id","next_cursor","office_id","reason","reservation_id","seat_id","starts_at","status","unchanged","unreadable"],"optional":[]},"get_place":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["amenities","average","bookable_as_whole","confirmation_id","count","desk_id","expires_at","favorite","image_available","image_requested","kind","label","level_id","mine","office_id","rating","reason","render","reservation_id","seat_id","seats","unchanged"],"optional":["name"]},"list_my_favorites":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"read","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","items","kind","label","mine","rating","reason","resource_id","unchanged"],"optional":[]},"get_my_statement":{"rpc":"member_statement","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","moneyTab"],"scope":"own","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"get_member_statement":{"rpc":"member_statement","dispatch":true,"authority":"permission","permission":"viewFinances","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"read","confirmation":"none","output":["accessory_supplement_by_rate","accessory_supplement_cents","active","amount_cents","balance_cents","confirmation_id","credits_cents","currency","default_fee_cents","default_overage_fee_cents","desk_supplement_cents","discount_percent","expires_at","extra_half_days","fee_cents","granted_half_days","included_half_days","level_supplement_cents","member_id","negotiated","office_supplement_cents","open_days","overage_cents","overage_fee_cents","overage_policy","overage_rate_cents","period","reason","remaining_half_days","subscription_pct","unchanged","used_half_days","valid_from","vat_percent"],"optional":[]},"list_my_invoices":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","invoicing"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","currency","expires_at","invoice_id","issued_at","items","kind","next_cursor","number","period","reason","total_cents","unchanged","voided"],"optional":[]},"create_reservation":{"rpc":"create_reservation_once","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"update_reservation":{"rpc":"update_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_in":{"rpc":"check_in_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"check_out":{"rpc":"check_out_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"cancel_reservation":{"rpc":"cancel_reservation","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"write","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"set_favorite":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"rate_place":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","placeFeedback"],"scope":"own","mutation":"write","confirmation":"none","output":["average","confirmation_id","count","expires_at","favorite","mine","reason","unchanged"],"optional":[]},"request_reservation_deletion":{"rpc":"request_reservation_deletion","dispatch":true,"authority":"self","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"request","confirmation":"none","output":["checked_in_at","checked_out_at","confirmation_id","desk_id","ends_at","event_id","expires_at","level_id","office_id","reason","reservation_id","seat_id","starts_at","state_digest","status","unchanged"],"optional":[]},"request_invoice_issue":{"rpc":"request_invoice_issue","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_invoice_void":{"rpc":"request_invoice_void","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_refund":{"rpc":"request_refund","dispatch":true,"authority":"permission","permission":"issueInvoices","features":["mcpAccess","invoicing"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","currency","event_id","expires_at","invoice_id","invoice_number","period","reason","total_cents","unchanged","voided"],"optional":[]},"request_member_status_change":{"rpc":"request_member_status_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"request_subscription_change":{"rpc":"request_subscription_change","dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["confirmation_id","event_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_member_term_changes":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"read","confirmation":"none","output":["applied_on","change_id","confirmation_id","effective_on","expires_at","group_id","items","kind","member_id","reason","state","to_pct","to_status","unchanged"],"optional":[]},"schedule_member_share_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["change_id","confirmation_id","effective_on","event_id","expires_at","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"schedule_member_pause":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"request","confirmation":"native","output":["bookings_in_free_months","change_id","confirmation_id","due","event_id","expires_at","first_free","member_id","member_status","reason","replayed","state","subscription_pct","unchanged"],"optional":[]},"cancel_member_term_change":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess"],"scope":"workspace","mutation":"write","confirmation":"native","output":["cancelled","change_id","confirmation_id","expires_at","member_id","member_status","reason","subscription_pct","unchanged"],"optional":[]},"list_pending_validations":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","event_id","expires_at","items","mine","next_cursor","reason","requested_at","type","unchanged"],"optional":[]},"get_validation":{"rpc":null,"dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"own","mutation":"read","confirmation":"none","output":["can_respond","confirmation_id","decisions","event_id","expires_at","reason","requested_at","status","type","unchanged"],"optional":[]},"respond_to_validation":{"rpc":"respond_to_event","dispatch":true,"authority":"member","permission":null,"features":["mcpAccess"],"scope":"workspace","mutation":"decision","confirmation":"native","output":["confirmation_id","decision_recorded","effect_applied","event_id","event_status","expires_at","reason","unchanged"],"optional":[]},"get_setup_status":{"rpc":"workspace_setup_status","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","applies","assistant","blocked_by","confirmation_id","estimate_minutes","expires_at","group","level","levels","manual","milestone","milestones","next_milestone","next_step","process","reached","ready","reason","required","route","state","step","steps","unchanged"],"optional":[]},"list_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["confirmation_id","current","expires_at","features","level","levels","needs","preset","presets","process","processes","reason","unchanged"],"optional":[]},"explain_setup_step":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["actor","assistant","blocked_by","confirmation_id","depends_on","estimate_minutes","expires_at","feature","group","manual","milestone","reason","required","route","state","step","steps","takes_credentials","unchanged","unlocks"],"optional":[]},"preview_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"read","confirmation":"none","output":["changes","confirmation_id","expires_at","from","gaps","level","needs","process","ready_to_apply","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"apply_setup_levels":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","from","level","levels","process","reason","switch_off","switch_on","to","unchanged"],"optional":[]},"mark_setup_step":{"rpc":"acknowledge_setup_step","dispatch":true,"authority":"permission","permission":"manageConfiguration","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","marked","reason","state","step","unchanged"],"optional":[]},"set_workspace_basics":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"set_member_permissions_preset":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageRoles","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"create_invitations":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageMembers","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","expires_at","invitation_id","reason","status","unchanged"],"optional":[]},"set_opening_hours":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","reason","to","unchanged"],"optional":[]},"add_closure_days":{"rpc":null,"dispatch":true,"authority":"permission","permission":"workspaceSettings","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","day","days","expires_at","reason","unchanged"],"optional":[]},"set_number_sequence":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","setupGuide"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changes","confirmation_id","expires_at","field","from","journal","preview","reason","to","unchanged"],"optional":[]},"create_membership_plan":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageBilling","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["confirmation_id","created","expires_at","percent","reason","unchanged"],"optional":[]},"set_payment_instructions":{"rpc":null,"dispatch":true,"authority":"permission","permission":"manageIntegrations","features":["mcpAccess","moneyTab"],"scope":"workspace","mutation":"write","confirmation":"native","output":["changed","confirmation_id","expires_at","reason","unchanged"],"optional":[]},"list_sessions":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["capacity","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","taken","unchanged","waiting"],"optional":[]},"book_session":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","expires_at","reason","replayed","state","unchanged","waiting_position"],"optional":[]},"cancel_session_booking":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"write","confirmation":"none","output":["booking_id","confirmation_id","expires_at","late","reason","replayed","state","unchanged"],"optional":[]},"list_my_session_bookings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessions"],"scope":"own","mutation":"read","confirmation":"none","output":["booking_id","cancel_deadline","confirmation_id","ends_at","expires_at","items","reason","service","session_id","starts_at","state","unchanged","waiting_position"],"optional":[]},"list_my_session_holdings":{"rpc":null,"dispatch":true,"authority":"self","permission":null,"features":["mcpAccess","sessionPasses"],"scope":"own","mutation":"read","confirmation":"none","output":["confirmation_id","expires_at","holding_id","items","kind","product","reason","sessions_left","state","unchanged","valid_from","valid_until"],"optional":[]}}}$json$::jsonb
$catalogue$;
revoke execute on function public.mcp_operation_catalogue() from public, anon;
grant execute on function public.mcp_operation_catalogue() to authenticated;

select public.set_deskilo_schema_version(1093);
