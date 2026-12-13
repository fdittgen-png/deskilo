-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (what each event type means for its decision and its readers moves from two function bodies to rows the same two
--  functions read; their answers are unchanged for every type there is. One event type and its validation policy row;
--  one session request operation; one command; one decision trigger on events; no row of a person changes)
--
-- #3635 (studio S6, slice 2) -- the check-in that came too late, as a correction to review; and the event types as rows.
--   * event_type_entries(event_type, waits_for_decision, view_permissions): one row per event type -- whether it waits
--     for a validators' decision, and who reads it beyond the person who asked and the person it is about. It holds
--     exactly what event_type_waits_for_decision and event_type_view_permissions answered (1108 with 1166's and 1167's
--     patches), and the two functions now read it: a type with no row waits for nothing (null) and is read by whoever
--     manages the configuration, as before. A new event type is one row between the markers below, never a
--     restatement of the two functions (event_type_registry_test). Global configuration, read only through the two
--     functions (definers); no client reads or writes it.
--   * A late check-in is a correction to review: session_late_check_in_v1 asks, for a place the closed attendance left
--     as no_show, that it counts as attended. The person asks for their own place, staff who check people in
--     (checkInSessions) for anyone's. The request is a pending `session_late_check_in` event of its own validation
--     domain (a policy row seeded in every business: one validation by an owner or an administrator, never the person
--     who asked nor the person it is about). One pending request per place: asked again, the same request answers.
--     Refused (DKO14) for a place already reviewed (`reviewed`), a place that is not a no-show (`not_no_show`), or a
--     session whose attendance is still open (`not_closed`: check the person in instead). There is no time limit for
--     asking: no setting bounds it, and an unanswered request expires as every pending request does.
--   * Accepted, the place becomes attended (checked in when the request was made, by its requester, by the path it was
--     asked from) and the use it spent comes back once (session_entitlement_give_back acts only on a use still spent);
--     the event records what was done under `applied`. A refusal leaves the no-show as it is. The decision applies in
--     an AFTER UPDATE trigger on events, never in respond_to_event.
-- Refusals: DKO14 reviewed, not_no_show, not_closed, unknown; DKN01 the sessions off; DKO10 a request id reused.

-- ── 1. the event type on the two check constraints ──────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    select pg_get_constraintdef(oid) into v_def from pg_constraint
     where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
    if v_def is null or position('CHECK (' in v_def) <> 1 then
      raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
    end if;
    if position(quote_literal('session_late_check_in') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'session_late_check_in'));
    end if;
  end loop;
end
$types$;

-- ── 2. the event types as rows ──────────────────────────────────────────────────────────────────────────────────────
create table public.event_type_entries (
  event_type text primary key check (event_type ~ '^[a-z][a-z_]*$'),
  -- true: a validators' decision settles it; false: it is told, nobody decides it
  waits_for_decision boolean not null,
  -- who reads it beyond the person who asked and the person it is about (any of these rights); empty: nobody else
  view_permissions text[] not null
);
select public.ensure_system_columns('event_type_entries');
select public.ensure_table_guards('public.event_type_entries');

-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('adjustment', false, '{viewFinances,issueInvoices}'),
('badge_security_alert', false, '{workspaceSettings}'),
('billing_party_link_requested', false, '{manageMembers}'),
('commitment_variance', true, '{managePurchases,viewFinances}'),
('credential_change', false, '{manageIntegrations}'),
('einvoice_outcome_unknown', false, '{issueInvoices}'),
('expense', true, '{approveExpenses,viewFinances}'),
('expense_repartition', true, '{approveExpenses,viewFinances}'),
('expense_schedule', true, '{approveExpenses,viewFinances}'),
('invoice_issue', true, '{viewFinances,issueInvoices}'),
('invoice_issued', false, '{viewFinances,issueInvoices}'),
('invoice_payment', true, '{viewFinances,issueInvoices}'),
('invoice_payment_reversed', false, '{viewFinances,issueInvoices}'),
('invoice_reminder', false, '{viewFinances,issueInvoices}'),
('invoice_void', true, '{viewFinances,issueInvoices}'),
('invoice_writeoff', true, '{viewFinances,issueInvoices}'),
('kiosk_device', false, '{workspaceSettings}'),
('lease_change', true, '{manageLease,viewFinances}'),
('matrix_change', true, '{manageRoles,manageMembers}'),
('member_join', true, '{manageMembers}'),
('member_roles_left', false, '{manageMembers}'),
('member_status_change', true, '{manageMembers}'),
('party_link_requested', false, '{manageMembers}'),
('payment', true, '{viewFinances,issueInvoices}'),
('payment_attempt_unreadable', false, '{viewFinances}'),
('payment_instructions_change', false, '{manageIntegrations}'),
('payment_terms_change', true, '{paymentTermsEdit,viewNegotiations}'),
('price_negotiation', true, '{viewNegotiations}'),
('privacy_incident', false, '{managePrivacy}'),
('quota', true, '{manageReservations,viewFinances,issueInvoices}'),
('refund', true, '{viewFinances,issueInvoices}'),
('reservation', true, '{manageReservations}'),
('reservation_delete', true, '{manageReservations}'),
('role_change', true, '{manageMembers}'),
('service_charge', true, '{viewFinances,issueInvoices}'),
('session_booked', false, '{}'),
('session_called_off', false, '{}'),
('session_late_check_in', true, '{checkInSessions}'),
('session_moved', false, '{}'),
('session_place_offered', false, '{}'),
('session_reminder', false, '{}'),
('settlement_review', false, '{viewFinances}'),
('space_reservation', true, '{manageReservations}'),
('stock_count_overdue', false, '{manageStock}'),
('stock_low', false, '{manageStock,managePurchases}'),
('subscription_change', true, '{manageMembers}'),
('supplier_party_link', false, '{managePurchases}'),
('usage_correction', true, '{viewFinances,issueInvoices}'),
('usage_record_delete', true, '{viewFinances,issueInvoices}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- The two functions read the rows: answered as before for every type there is, and for a type with no row.
-- restates 1108
create or replace function public.event_type_waits_for_decision(p_type text)
returns boolean language sql stable security definer set search_path = public as $fn$
  select e.waits_for_decision from public.event_type_entries e where e.event_type = p_type
$fn$;
revoke execute on function public.event_type_waits_for_decision(text) from public, anon;
grant execute on function public.event_type_waits_for_decision(text) to authenticated;

-- restates 1108
create or replace function public.event_type_view_permissions(p_type text)
returns text[] language sql stable security definer set search_path = public as $fn$
  select coalesce((select e.view_permissions from public.event_type_entries e where e.event_type = p_type),
                  array['manageConfiguration'])
$fn$;
revoke execute on function public.event_type_view_permissions(text) from public, anon;
grant execute on function public.event_type_view_permissions(text) to authenticated;

-- ── 3. the late check-in's rule ─────────────────────────────────────────────────────────────────────────────────────
-- the domain is never ungoverned: one validation by an owner or an administrator, seeded where a business has no rule
insert into public.validation_policies
  (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential)
select w.id, 'session_late_check_in', 1, true, false, 'admins', false
  from public.workspaces w
 where not exists (select 1 from public.validation_policies p
                    where p.workspace_id = w.id and p.event_type = 'session_late_check_in');

-- one open request per place
create unique index if not exists events_session_late_check_in_pending on public.events ((payload ->> 'booking_id'))
  where type = 'session_late_check_in' and status = 'pending';

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in'));

-- ── 4. asking ───────────────────────────────────────────────────────────────────────────────────────────────────────
-- [p_booking_id] a place the closed attendance left as no_show: the person asks for their own, staff holding
-- checkInSessions for anyone's. Answers the pending request (a new one, or the one already open for the place).
create or replace function public.session_late_check_in_v1(
  p_workspace_id uuid,
  p_request_id uuid,
  p_booking_id uuid,
  p_reason text default ''
)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_me public.members;
  v_b public.session_bookings;
  v_s public.sessions;
  v_via text;
  v_event uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if v_me.id is not null and v_b.member_id = v_me.id then
    v_via := 'me';
  elsif v_me.id is not null and v_b.id is not null and public.has_permission(p_workspace_id, 'checkInSessions') then
    v_via := 'roster';
  end if;
  -- anyone else is told there is no such place
  if v_via is null or p_request_id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'late_check_in',
    md5(concat_ws('|', auth.uid(), p_booking_id, btrim(coalesce(p_reason, '')))));
  if v_done is not null then
    return v_done;
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  -- one review per place: a decided request (accepted or refused) is never asked again
  if exists (select 1 from public.events e
              where e.workspace_id = p_workspace_id and e.type = 'session_late_check_in'
                and e.payload ->> 'booking_id' = p_booking_id::text and e.status in ('confirmed', 'rejected')
                and public.event_readable(p_workspace_id, e.type, e.actor_member_id, e.subject_member_id)) then
    perform public.refuse('DKO14', '{"reason": "reviewed"}'::jsonb, 'this late check-in was already reviewed');
  end if;
  if v_b.state <> 'no_show' then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'not_no_show', 'state', v_b.state),
      'this place is not marked as not come');
  end if;
  if v_s.state <> 'completed' then
    perform public.refuse('DKO14', '{"reason": "not_closed"}'::jsonb,
      'the attendance of this session is still open: check the person in');
  end if;
  select e.id into v_event from public.events e
   where e.workspace_id = p_workspace_id and e.type = 'session_late_check_in' and e.status = 'pending'
     and e.payload ->> 'booking_id' = p_booking_id::text
     -- the person and staff who check people in both read it: the reading rule changes nothing for them
     and public.event_readable(p_workspace_id, e.type, e.actor_member_id, e.subject_member_id);
  if v_event is null then
    insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
    values (p_workspace_id, 'session_late_check_in', 'submitted', v_me.id, v_b.member_id,
            jsonb_build_object('booking_id', v_b.id, 'session_id', v_s.id,
                               'service', coalesce((select v.name from public.services v
                                                     where v.workspace_id = p_workspace_id and v.id = v_s.service_id), ''),
                               'starts_at', v_s.starts_at, 'ends_at', v_s.ends_at, 'via', v_via,
                               'reason', left(btrim(coalesce(p_reason, '')), 300), 'request_id', p_request_id),
            'pending')
    returning id into v_event;
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id,
    'state', v_b.state, 'pending', true, 'event_id', v_event, 'replayed', false));
end;
$fn$;
revoke execute on function public.session_late_check_in_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_late_check_in_v1(uuid, uuid, uuid, text) to authenticated;

-- ── 5. the decision ─────────────────────────────────────────────────────────────────────────────────────────────────
-- Accepted: a place still marked no_show becomes attended and the use it spent comes back once; anything else (a place
-- that moved meanwhile) changes nothing. What was done is recorded on the event under `applied`.
create or replace function public.session_late_check_in_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_b public.session_bookings;
  v_back jsonb;
begin
  if new.type <> 'session_late_check_in' or new.status <> 'confirmed' or old.status = 'confirmed' then
    return new;
  end if;
  select * into v_b from public.session_bookings b
   where b.workspace_id = new.workspace_id and b.id = (new.payload ->> 'booking_id')::uuid for update;
  if v_b.state is distinct from 'no_show' then
    update public.events set payload = payload || '{"applied": {"attended": false, "given_back": false}}'::jsonb
     where id = new.id;
    return new;
  end if;
  update public.session_bookings
     set state = 'attended', checked_in_at = new.created_at, checked_in_by = new.actor_member_id,
         checked_in_via = new.payload ->> 'via'
   where id = v_b.id;
  v_back := public.session_entitlement_give_back(new.workspace_id, v_b.id);
  update public.events
     set payload = payload || jsonb_build_object('applied', jsonb_build_object('attended', true,
                     'given_back', coalesce((v_back ->> 'given_back')::boolean, false), 'use_id', v_back -> 'use_id'))
   where id = new.id;
  return new;
end;
$fn$;
revoke execute on function public.session_late_check_in_decided() from public, anon, authenticated;
drop trigger if exists events_session_late_check_in on public.events;
create trigger events_session_late_check_in
  after update of status on public.events
  for each row execute function public.session_late_check_in_decided();

select public.set_deskilo_schema_version(1174);
