-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two rights; three settings; three nullable columns on session_bookings; two operations on session_requests; six
-- commands and reads; one job; one lexicon key; no row changes)
--
-- #3635 (v3, studio S6, PR 1) -- the practitioner's day and the door: who came to a session.
--   * Rights: viewRoster (read a session's roster and the day's sessions) and checkInSessions (check a person in, mark
--     who did not come). Administrator defaults; nothing is granted by a business kind or by linking a practitioner to
--     an account. role_permission_catalog, has_permission_raw and member_permission_raw are restated from their live
--     definitions (1055) with the two added.
--   * session_check_in_v1 (the roster, checkInSessions), session_check_in_me_v1 (the person on their own booking) and
--     session_check_in_door_v1 (an enrolled tablet with the person's badge) share one core: a booked, held or
--     not-come place becomes attended, with when, by whom and by which path. Asked again, the same answer.
--     The windows are settings: staff and the door from sessions.check_in_opens_minutes before the start, the person
--     from sessions.self_check_in_minutes before it (0: not from Me) until its end, and never over a place staff marked
--     not come; staff and the door until the attendance closes.
--   * session_mark_attendance_v1 (checkInSessions): before the close, a booked or attended place is marked not come,
--     or brought back to booked.
--   * session_roster_v1 and session_my_day_v1 (viewRoster): a session's places with the person's name, and the
--     sessions of a span (the caller's own as a linked practitioner, or all of them).
--   * session_attendance_close_tick (every five minutes): sessions.attendance_close_minutes after a session's end,
--     every place still booked, held or marked not come becomes no_show under the no-show rule the booking was made
--     under (nothing: the use comes back once; credit: it stays spent), and the session is completed.
-- Refusals: DKO14 a check-in or a mark refused (the detail names why); DKN01 a right is missing or the feature is off;
-- DKO10 a request id reused for another request.

-- ── 1. the rights ──────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1055
create or replace function public.role_permission_catalog()
 RETURNS text[]
 LANGUAGE sql
 IMMUTABLE
AS $function$
  select array[
    'manageRoles','manageMembers','manageValidation','workspaceSettings',
    'issueInvoices','viewFinances','manageDocuments','manageServices',
    'approveExpenses','viewNegotiations','manageNegotiations','paymentTermsEdit',
    'manageSites','manageBilling','manageReservations','operateKiosk','exportData',
    'designDocuments','viewPersonalData','manageIntegrations','manageConfiguration',
    'deployToProd','deployToDev','accessProd','viewAnalytics',
    'useMessages','makeReservations','viewCalendar','viewDirectory',
    'viewMyMoney','viewDocuments','managePurchases','recordOutgoingPayments',
    'manageLease','managePrivacy','viewStock','manageStock','approveStockAdjustments',
    'manageBillingCustomers','countStock','configureTill', 'overrideTillPrice', 'approveCounterDiscounts',
    'viewRoster', 'checkInSessions'];
$function$;

-- restates 1055
create or replace function public.has_permission_raw(ws uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
     where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = ws
    where m.workspace_id = ws and m.user_id = auth.uid() and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm else true end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm in ('manageMembers','manageDocuments','manageServices','approveExpenses',
                                 'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
                                 'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
                                 'deployToDev','accessProd','viewAnalytics','configureTill', 'overrideTillPrice', 'approveCounterDiscounts',
                                 'viewRoster', 'checkInSessions') end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;

-- restates 1055
create or replace function public.member_permission_raw(p_member_id uuid, perm text)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
     where m.id = p_member_id and m.status = 'active'
       and public.feature_effective_in(w.feature_flags, 'customRoles')
       and perm = any(public.member_custom_permissions(m.id)))
  or exists (
    select 1 from public.members m join public.workspaces w on w.id = m.workspace_id
    where m.id = p_member_id and m.status = 'active'
      and ( m.is_owner
        or (m.co_owner = 'active' and (case when w.role_permissions ? 'co_owner' then w.role_permissions->'co_owner' ? perm else true end))
        or (m.is_admin and (
             (case when w.role_permissions ? 'admin' then w.role_permissions->'admin' ? perm
                   else perm in ('manageMembers','manageDocuments','manageServices','approveExpenses',
                                 'viewFinances','viewNegotiations','manageNegotiations','paymentTermsEdit',
                                 'manageSites','manageReservations','operateKiosk','exportData','viewPersonalData',
                                 'deployToDev','accessProd','viewAnalytics','configureTill', 'overrideTillPrice', 'approveCounterDiscounts',
                                 'viewRoster', 'checkInSessions') end)
             or (perm = 'issueInvoices' and public.feature_effective_in(w.feature_flags, 'adminInvoicing'))))
        or (not m.is_admin and not m.is_owner and m.co_owner <> 'active' and w.role_permissions ? 'member' and w.role_permissions->'member' ? perm)));
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;
revoke execute on function public.has_permission_raw(uuid, text) from public, anon;
revoke execute on function public.member_permission_raw(uuid, text) from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions"],"process":"workspaceAccess"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions"],"process":"workspaceAccess"}'),
('workspace.lexicon.{locale}.sessionRosterParticipants', '{"entity":"lexicon","type":"text","portability":"literal","absent":"inherit","process":"operations"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- ── 2. the settings ────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.check_in_opens_minutes', 'int', '30'::jsonb, 0, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session check-in (#3635)', 'How many minutes before a session staff and the door can check people in.'),
('sessions.self_check_in_minutes', 'int', '15'::jsonb, 0, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session check-in (#3635)', 'How many minutes before a session a person can check themselves in from the app. 0: only staff and the door check people in.'),
('sessions.attendance_close_minutes', 'int', '30'::jsonb, 0, 10080, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session check-in (#3635)', 'How many minutes after a session its attendance closes: whoever has not come is then a no-show.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- ── 3. who came, on the booking ────────────────────────────────────────────────────────────────────────────────────
-- audience: all row readers (as readable as the booking: its person, and whoever manages the services)
alter table public.session_bookings
  add column if not exists checked_in_at timestamptz,
  add column if not exists checked_in_by uuid,
  add column if not exists checked_in_via text check (checked_in_via in ('roster', 'me', 'door'));
alter table public.session_bookings
  add constraint session_bookings_checked_in_whole check ((checked_in_at is null) = (checked_in_via is null)),
  add constraint session_bookings_checked_in_by_member foreign key (workspace_id, checked_in_by)
    references public.members (workspace_id, id) on delete set null (checked_in_by);
alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check check (operation in ('book', 'cancel', 'check_in', 'attendance'));

-- ── 4. the check-in ────────────────────────────────────────────────────────────────────────────────────────────────
-- The minutes of a business's setting, as an interval.
create or replace function public.session_setting_minutes(p_workspace_id uuid, p_key text)
returns interval language sql stable security definer set search_path = public as $fn$
  select make_interval(mins => coalesce((public.setting_value(p_workspace_id, p_key) #>> '{}')::int, 0))
$fn$;
revoke execute on function public.session_setting_minutes(uuid, text) from public, anon, authenticated;

-- One booking checked in by [p_via]: the windows, the states, the answer. Called by the three commands only.
create or replace function public.session_check_in_core(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid,
  p_via text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_me uuid;
  v_opens interval;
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
  v_opens := public.session_setting_minutes(p_workspace_id,
    case when p_via = 'me' then 'sessions.self_check_in_minutes' else 'sessions.check_in_opens_minutes' end);
  if now() < v_s.starts_at - v_opens then
    perform public.refuse('DKO14', '{"reason": "too_early"}'::jsonb, 'the check-in of this session is not open yet');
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
$fn$;
revoke execute on function public.session_check_in_core(uuid, uuid, uuid, text) from public, anon, authenticated;

-- From the roster: whoever checks people in to the business's sessions.
create or replace function public.session_check_in_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'checking people in is not allowed');
  end if;
  if p_request_id is null or not exists (select 1 from public.session_bookings b
                                           where b.workspace_id = p_workspace_id and b.id = p_booking_id) then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, p_booking_id, 'roster');
end;
$fn$;
revoke execute on function public.session_check_in_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_check_in_v1(uuid, uuid, uuid) to authenticated;

-- From Me: the person on their own booking, inside the business's self check-in window.
create or replace function public.session_check_in_me_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or not exists (
       select 1 from public.session_bookings b join public.members m on m.id = b.member_id
        where b.workspace_id = p_workspace_id and b.id = p_booking_id
          and m.user_id = auth.uid() and m.status = 'active') then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  if public.session_setting_minutes(p_workspace_id, 'sessions.self_check_in_minutes') = make_interval() then
    perform public.refuse('DKO14', '{"reason": "not_from_me"}'::jsonb, 'this business checks people in at the door');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, p_booking_id, 'me');
end;
$fn$;
revoke execute on function public.session_check_in_me_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.session_check_in_me_v1(uuid, uuid, uuid) to authenticated;

-- At the door: an enrolled tablet with the person's badge; their place in the session that is open for check-in now.
create or replace function public.session_check_in_door_v1(p_workspace_id uuid, p_request_id uuid, p_badge_token text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_booking uuid;
  v_opens interval;
  v_closes interval;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not exists (select 1 from public.members k where k.workspace_id = p_workspace_id and k.user_id = auth.uid()
                     and k.status = 'active' and k.is_kiosk) then
    perform public.refuse('DKN01', null, 'checking people in at the door is not allowed');
  end if;
  select b.member_id into v_member from public.member_badges b join public.members m on m.id = b.member_id
   where b.workspace_id = p_workspace_id and b.token_hash = public.badge_token_hash(p_badge_token)
     and b.revoked_at is null and m.status = 'active';
  if p_request_id is null or v_member is null then
    perform public.refuse('DKO14', '{"reason": "badge_unknown"}'::jsonb, 'badge not recognized');
  end if;
  v_opens := public.session_setting_minutes(p_workspace_id, 'sessions.check_in_opens_minutes');
  v_closes := public.session_setting_minutes(p_workspace_id, 'sessions.attendance_close_minutes');
  -- the place in the session nearest its start among those open for check-in now
  select b.id into v_booking from public.session_bookings b join public.sessions s on s.id = b.session_id
   where b.workspace_id = p_workspace_id and b.member_id = v_member
     and b.state in ('booked', 'held', 'no_show', 'attended') and s.state = 'scheduled'
     and now() between s.starts_at - v_opens and s.ends_at + v_closes
   order by (b.state = 'attended'), abs(extract(epoch from (s.starts_at - now()))), s.id
   limit 1;
  if v_booking is null then
    perform public.refuse('DKO14', '{"reason": "no_booking"}'::jsonb, 'no place booked in a session now');
  end if;
  return public.session_check_in_core(p_workspace_id, p_request_id, v_booking, 'door')
      || jsonb_build_object('member_id', v_member);
end;
$fn$;
revoke execute on function public.session_check_in_door_v1(uuid, uuid, text) from public, anon;
grant execute on function public.session_check_in_door_v1(uuid, uuid, text) to authenticated;

-- ── 5. who did not come, before the close ──────────────────────────────────────────────────────────────────────────
-- p_came false: a booked or attended place is marked not come; true: a place marked not come is booked again.
create or replace function public.session_mark_attendance_v1(p_workspace_id uuid, p_request_id uuid,
  p_booking_id uuid, p_came boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_state text;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'marking who came is not allowed');
  end if;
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
revoke execute on function public.session_mark_attendance_v1(uuid, uuid, uuid, boolean) from public, anon;
grant execute on function public.session_mark_attendance_v1(uuid, uuid, uuid, boolean) to authenticated;

-- ── 6. the roster and the day ──────────────────────────────────────────────────────────────────────────────────────
-- A session and its places: each person's name, state and check-in. Waiting and cancelled places are not on it.
create or replace function public.session_roster_v1(p_workspace_id uuid, p_session_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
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
revoke execute on function public.session_roster_v1(uuid, uuid) from public, anon;
grant execute on function public.session_roster_v1(uuid, uuid) to authenticated;

-- The sessions of a span of at most fourteen days: the caller's own as a linked practitioner (p_mine), or all of them;
-- each with its places booked and checked in.
create or replace function public.session_my_day_v1(p_workspace_id uuid, p_from timestamptz, p_to timestamptz,
  p_mine boolean default true)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'viewRoster') then
    perform public.refuse('DKN01', null, 'reading the roster is not allowed');
  end if;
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
revoke execute on function public.session_my_day_v1(uuid, timestamptz, timestamptz, boolean) from public, anon;
grant execute on function public.session_my_day_v1(uuid, timestamptz, timestamptz, boolean) to authenticated;

-- ── 7. the close ───────────────────────────────────────────────────────────────────────────────────────────────────
-- After a session's end and its business's close minutes: whoever did not come is a no-show under the rule their
-- booking was made under, once, and the session is completed. Returns how many sessions it closed.
create or replace function public.session_attendance_close_tick()
returns int language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_cost text;
  v_closed int := 0;
begin
  for v_s in
    select s.* from public.sessions s
     where s.state = 'scheduled'
       and s.ends_at + public.session_setting_minutes(s.workspace_id, 'sessions.attendance_close_minutes') < now()
     order by s.ends_at, s.id
     for update skip locked
  loop
    for v_b in
      select * from public.session_bookings b
       where b.session_id = v_s.id and b.state in ('booked', 'held', 'no_show')
       order by b.id for update
    loop
      select r.rules ->> 'no_show_cost' into v_cost from public.session_rule_versions r
       where r.workspace_id = v_s.workspace_id and r.service_id = v_s.service_id and r.version = v_b.rule_version;
      update public.session_bookings set state = 'no_show', held_until = null where id = v_b.id;
      if coalesce(v_cost, 'credit') = 'nothing' then
        perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
      end if;
    end loop;
    update public.sessions set state = 'completed' where id = v_s.id;
    v_closed := v_closed + 1;
  end loop;
  return v_closed;
end;
$fn$;
revoke execute on function public.session_attendance_close_tick() from public, anon, authenticated;
grant execute on function public.session_attendance_close_tick() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-attendance')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-attendance');
    perform cron.schedule('deskilo-session-attendance', '*/5 * * * *', $job$select public.session_attendance_close_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_attendance_close_tick() instead';
  end if;
end
$cron$;

-- ── 8. the participant's word ──────────────────────────────────────────────────────────────────────────────────────
-- restates 1091
CREATE OR REPLACE FUNCTION public.lexicon_allowed_keys()
 RETURNS TABLE(key text, placeholders text[])
 LANGUAGE sql
 STABLE
AS $function$
  select * from (values
    -- the plan legend
    ('legendFree','{}'::text[]),('legendReserved','{}'::text[]),
    ('legendOccupied','{}'::text[]),('legendMine','{}'::text[]),
    ('legendBlocked','{}'::text[]),('legendClosed','{}'::text[]),
    -- #1597: the simple profile's one word for blocked AND closed
    ('legendUnavailable','{}'::text[]),
    ('reserveClosedShort','{}'::text[]),
    -- what a space is made of
    ('spaceKindSeat','{}'::text[]),('spaceKindDesk','{}'::text[]),
    ('spaceKindOffice','{}'::text[]),('spaceKindLevel','{}'::text[]),
    ('levelDetail','{}'::text[]),('deskDetail','{}'::text[]),
    -- the shell's destinations
    ('tabPlan','{}'::text[]),('tabCalendar','{}'::text[]),
    ('tabEvents','{}'::text[]),('tabMoney','{}'::text[]),
    ('directoryTitle','{}'::text[]),('messagesTitle','{}'::text[]),
    -- reserving
    ('shellReserveButton','{}'::text[]),('planReserveButton','{}'::text[]),
    ('levelReserveButton','{}'::text[]),
    ('planMorningChip','{}'::text[]),('planAfternoonChip','{}'::text[]),
    ('planFromLabel','{}'::text[]),('planDurationLabel','{}'::text[]),
    ('planBookForLabel','{}'::text[]),('planCheckInTitle','{}'::text[]),
    ('planCheckInButton','{}'::text[]),
    ('reserveMonthView','{}'::text[]),('reserveDayView','{}'::text[]),
    ('reserveWeekView','{}'::text[]),('reserveFullDayChip','{}'::text[]),
    -- #3641: the sessions, what is given and who gives it
    ('sessionBookingTitle','{}'::text[]),('sessionTimetableService','{}'::text[]),
    ('sessionPractitionersTitle','{}'::text[]),('sessionTimetablePractitioner','{}'::text[]),
    -- #3635: who comes to a session, on its roster
    ('sessionRosterParticipants','{}'::text[])
  ) as t(key, placeholders);
$function$;
revoke execute on function public.lexicon_allowed_keys() from public, anon;
grant  execute on function public.lexicon_allowed_keys() to authenticated;

select public.set_deskilo_schema_version(1097);
