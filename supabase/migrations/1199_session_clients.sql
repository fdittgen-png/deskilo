-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one right; two operations on session_requests; the booking core gains a defaulted parameter; two reads; two
-- commands; no row changes)
--
-- #3635 (studio S6) and #4356 (studio S19, step 2 of #3638) -- the practitioner's phone: a walk-in added to a session's
-- roster, and an appointment booked for a client.
--   * Right bookOwnAppointments: book an appointment for a client with oneself as the practitioner, and find one's
--     clients by name. Not an administrator default (whoever books for any practitioner holds manageReservations or
--     manageServices already); nothing is granted by a business kind or by linking a practitioner to an account.
--     role_permission_catalog is restated from its live definition (1197) with it added; has_permission_raw and
--     member_permission_raw keep their administrator lists.
--   * session_clients_v1: a client found by name, at most twenty, with the name only and when the caller's own
--     practitioner last had them in a session. No balance, no record, nothing of another practitioner.
--   * session_book_for_client_options_v1: the services booked as appointments the caller may book for a client, each
--     with the practitioners they may book with: their own linked practitioner, or every one for whoever books for
--     any practitioner.
--   * appointment_book_for_client_v1: one appointment for an existing client, or for a new one with a name only, under
--     the single appointment core (its refusals, its deposit and its next free times unchanged). A holder of
--     bookOwnAppointments books only with their own practitioner: checked here, never by a screen. The booking keeps
--     who made it, so a booking the practitioner made, which the customer neither attended nor confirmed, opens no
--     client record to them.
--   * session_walk_in_v1 (checkInSessions): an existing client, or a new one with a name only, booked into a session
--     and checked in from the roster in one step, under the booking core and the check-in core: the same places, the
--     same payment (a priced session takes what the person holds) and the same check-in window.
--   * A new client is the accountless customer record a guest pass makes (origin guest): a name, no sign-in, no
--     subscription, no community membership. Two clients of one name stay two records; the screen offers the ones it
--     finds before a new one is made.
--   * The booking core counts a person checked in as holding their place (it counted only booked, held and offered
--     places, so a class with people already in looked emptier than it was, at the door or when booking closes after
--     the check-in opens).
--   * Both commands answer again with their first answer for the same request id (session_requests).
-- Refusals: DKN01 a right is missing or the feature is off; DKO08 own_only (another practitioner's appointment),
-- client_name (no client and no name), not_allowed (a client who is not an active person of the business), and the
-- booking core's; DKO14 the check-in core's; DKO10 a request id reused for another request.

-- ── 1. the right ───────────────────────────────────────────────────────────────────────────────────────────────────
-- restates 1197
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
    'viewRoster', 'checkInSessions',
    'readClientRecords', 'writeClientRecords', 'recordClientConsent', 'administerClientRecords',
    'bookOwnAppointments'];
$function$;
revoke execute on function public.role_permission_catalog() from public, anon;

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('tables.workspace_roles[].permissions', '{"entity":"workspace_roles","type":"list","portability":"literal","absent":"inherit","key":"key","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments"],"process":"workspaceAccess"}'),
('workspace.role_permissions.admin', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments"],"process":"workspaceAccess"}'),
('workspace.role_permissions.co_owner', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments"],"process":"workspaceAccess"}'),
('workspace.role_permissions.member', '{"entity":"roles","type":"list","portability":"literal","absent":"registry_default","values":["manageRoles","manageMembers","manageValidation","workspaceSettings","issueInvoices","viewFinances","manageDocuments","manageServices","approveExpenses","viewNegotiations","manageNegotiations","paymentTermsEdit","manageSites","manageBilling","manageReservations","operateKiosk","exportData","designDocuments","viewPersonalData","manageIntegrations","manageConfiguration","deployToProd","deployToDev","accessProd","viewAnalytics","useMessages","makeReservations","viewCalendar","viewDirectory","viewMyMoney","viewDocuments","managePurchases","recordOutgoingPayments","manageLease","managePrivacy","viewStock","manageStock","approveStockAdjustments","manageBillingCustomers","countStock","configureTill","overrideTillPrice","approveCounterDiscounts","viewRoster","checkInSessions","readClientRecords","writeClientRecords","recordClientConsent","administerClientRecords","bookOwnAppointments"],"process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client'));

-- ── 2. who may book for any practitioner, and the caller ───────────────────────────────────────────────────────────
create or replace function public.session_books_for_anyone(p_workspace_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.has_permission(p_workspace_id, 'manageReservations')
      or public.has_permission(p_workspace_id, 'manageServices')
$fn$;
revoke execute on function public.session_books_for_anyone(uuid) from public, anon, authenticated;

create or replace function public.session_caller_member(p_workspace_id uuid)
returns uuid language sql stable security definer set search_path = public as $fn$
  select m.id from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active'
$fn$;
revoke execute on function public.session_caller_member(uuid) from public, anon, authenticated;

-- ── 3. a new client: a name only ───────────────────────────────────────────────────────────────────────────────────
-- The accountless customer record of a guest pass (0685): active, origin guest, no account, no subscription share, no
-- overage, a consumer; who wrote the name is logged as for any profile someone creates. Called by the two commands
-- only, after their request began (a replay never makes a second one).
create or replace function public.session_client_create(p_workspace_id uuid, p_client jsonb)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_identity jsonb;
  v_id uuid;
begin
  v_identity := public.managed_identity_clean(jsonb_strip_nulls(jsonb_build_object(
    'first_name', p_client ->> 'first_name', 'last_name', p_client ->> 'last_name')));
  if public.managed_identity_name(v_identity) = '' then
    perform public.refuse('DKO08', '{"reason": "client_name"}'::jsonb, 'a new client needs a name');
  end if;
  insert into public.members
    (workspace_id, user_id, is_admin, status, managed_identity, managed_by, managed_access, managed_name, origin,
     subscription_pct, overage_policy, customer_capacity)
  values (p_workspace_id, null, false, 'active', public.managed_identity_public(v_identity), auth.uid(), '{}'::jsonb,
          public.managed_identity_name(v_identity), 'guest', 0, 'blocked', 'consumer')
  returning id into v_id;
  update public.members set member_number = public.next_document_number(p_workspace_id, 'member')
   where id = v_id and member_number = '';
  insert into public.managed_identities (member_id, workspace_id, identity) values (v_id, p_workspace_id, v_identity);
  insert into public.data_access_log (workspace_id, actor_member_id, subject_member_id, category)
  values (p_workspace_id, public.session_caller_member(p_workspace_id), v_id, 'profile');
  return v_id;
end;
$fn$;
revoke execute on function public.session_client_create(uuid, jsonb) from public, anon, authenticated;

-- The caller's own client: an accountless record the caller made, or a person booked with the caller's practitioner.
-- Who may book for anyone needs none of it; everyone else books and finds only their own clients. Booking rights only:
-- the client records keep their own rule (#4182).
create or replace function public.session_client_is_mine(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.members m
                  where m.workspace_id = p_workspace_id and m.id = p_member_id and m.user_id is null
                    and m.managed_by = auth.uid())
      or exists (select 1 from public.session_bookings b
                   join public.sessions s on s.id = b.session_id
                   join public.session_practitioners p on p.id = s.practitioner_id
                  where b.workspace_id = p_workspace_id and b.member_id = p_member_id
                    and p.member_id = public.session_caller_member(p_workspace_id)
                    and b.state in ('booked', 'held', 'attended', 'no_show'))
$fn$;
revoke execute on function public.session_client_is_mine(uuid, uuid) from public, anon, authenticated;

-- The client a command acts for: [p_member_id], an active person of the business the caller may book for (anyone's
-- for who books for anyone, the caller's own clients for everyone else), or a new one named by [p_client].
create or replace function public.session_client_of(p_workspace_id uuid, p_member_id uuid, p_client jsonb)
returns uuid language plpgsql security definer set search_path = public as $fn$
begin
  if p_member_id is not null then
    if not exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                    and m.status = 'active')
       or not (public.session_books_for_anyone(p_workspace_id)
               or public.session_may_act_for(p_workspace_id, p_member_id)
               or public.session_client_is_mine(p_workspace_id, p_member_id)) then
      perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
    end if;
    return p_member_id;
  end if;
  if p_client is null then
    perform public.refuse('DKO08', '{"reason": "client_name"}'::jsonb, 'a client or a new client''s name is needed');
  end if;
  return public.session_client_create(p_workspace_id, p_client);
end;
$fn$;
revoke execute on function public.session_client_of(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 4. finding a client ────────────────────────────────────────────────────────────────────────────────────────────
create or replace function public.session_clients_v1(p_workspace_id uuid, p_query text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_query text := btrim(coalesce(p_query, ''));
  v_me uuid;
  v_all boolean;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'checkInSessions')
             or public.has_permission(p_workspace_id, 'bookOwnAppointments')
             or public.session_books_for_anyone(p_workspace_id)) then
    perform public.refuse('DKN01', null, 'finding a client is not allowed');
  end if;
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
revoke execute on function public.session_clients_v1(uuid, text) from public, anon;
grant execute on function public.session_clients_v1(uuid, text) to authenticated;

-- ── 5. what the caller may book for a client ───────────────────────────────────────────────────────────────────────
create or replace function public.session_book_for_client_options_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_any boolean;
  v_me uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'bookOwnAppointments') then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  v_me := public.session_caller_member(p_workspace_id);
  return coalesce((
    select jsonb_agg(jsonb_build_object('id', x.id, 'name', x.name, 'duration_minutes', x.duration_minutes,
                                        'practitioners', x.practitioners) order by lower(x.name), x.id)
      from (select sv.id, sv.name, sv.duration_minutes,
                   (select jsonb_agg(jsonb_build_object('id', p.id, 'name', p.display_name)
                                     order by lower(p.display_name), p.id)
                      from public.session_practitioners p
                      join public.session_practitioner_services ps on ps.practitioner_id = p.id and ps.service_id = sv.id
                     where p.workspace_id = p_workspace_id and p.retired_at is null
                       and (v_any or p.member_id = v_me)) as practitioners
              from public.services sv
             where sv.workspace_id = p_workspace_id and sv.offered_as = 'appointment' and sv.active
               and sv.duration_minutes is not null) x
     where x.practitioners is not null), '[]'::jsonb);
end;
$fn$;
revoke execute on function public.session_book_for_client_options_v1(uuid) from public, anon;
grant execute on function public.session_book_for_client_options_v1(uuid) to authenticated;

-- ── 6. an appointment for a client ─────────────────────────────────────────────────────────────────────────────────
create or replace function public.appointment_book_for_client_v1(p_workspace_id uuid, p_request_id uuid,
  p_service_id uuid, p_practitioner_id uuid, p_starts_at timestamptz, p_member_id uuid default null,
  p_client jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_any boolean;
  v_member uuid;
  v_answer jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessionAppointments') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the appointments are off');
  end if;
  v_any := public.session_books_for_anyone(p_workspace_id);
  if not v_any and not public.has_permission(p_workspace_id, 'bookOwnAppointments') then
    perform public.refuse('DKN01', null, 'booking for a client is not allowed');
  end if;
  -- a holder of bookOwnAppointments alone books with the practitioner linked to them, and with no other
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
    'replayed', false));
end;
$fn$;
revoke execute on function public.appointment_book_for_client_v1(uuid, uuid, uuid, uuid, timestamptz, uuid, jsonb)
  from public, anon;
grant execute on function public.appointment_book_for_client_v1(uuid, uuid, uuid, uuid, timestamptz, uuid, jsonb)
  to authenticated;

-- ── 7. a walk-in ───────────────────────────────────────────────────────────────────────────────────────────────────
-- The booking core gains [p_at_door] (false for every earlier caller): a person added at the door is booked past the
-- booking window, with every other rule of the core (the places, the same hour, the most places, the payment).
-- The places taken count the people already checked in: before, a place was free again once its person came in.
drop function if exists public.session_book_core(uuid, uuid, uuid, boolean);
-- restates 1078: 5 of 90 lines change
create or replace function public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid,
  p_may_wait boolean, p_at_door boolean default false)
returns public.session_bookings language plpgsql security definer set search_path = public as $fn$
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
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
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
  select count(*)::int into v_live from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held', 'offered', 'attended');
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
  insert into public.session_bookings (workspace_id, session_id, member_id, state, rule_version, cancel_deadline)
  values (p_workspace_id, v_s.id, p_member_id, 'booked', v_version.version,
          v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int))
  returning * into v_b;
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03)
  if coalesce(v_s.offered_price_minor, 0) > 0 then
    perform public.session_entitlement_take(p_workspace_id, v_b.id);
  end if;
  return v_b;
end;
$fn$;
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean, boolean) from public, anon, authenticated;

create or replace function public.session_walk_in_v1(p_workspace_id uuid, p_request_id uuid, p_session_id uuid,
  p_member_id uuid default null, p_client jsonb default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_member uuid;
  v_b public.session_bookings;
  v_in jsonb;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not public.has_permission(p_workspace_id, 'checkInSessions') then
    perform public.refuse('DKN01', null, 'checking people in is not allowed');
  end if;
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
revoke execute on function public.session_walk_in_v1(uuid, uuid, uuid, uuid, jsonb) from public, anon;
grant execute on function public.session_walk_in_v1(uuid, uuid, uuid, uuid, jsonb) to authenticated;

select public.set_deskilo_schema_version(1199);
