-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (eleven settings; nine nullable service columns; two new tables; the booking and cancelling commands; nothing stored
--  changes)
--
-- #3632 (v3, studio S3.A and S3.B) -- booking a place in a session, and cancelling it, through one server path for the app,
-- the kiosk and (later, S12) an assistant.
--   * The rules: business defaults in the settings registry (sessions.*), overridden per service by nullable columns
--     (services.session_*): when booking opens (days before) and closes (minutes before), the cancellation deadline (hours
--     before), what a late cancellation and a no-show cost (the place's credit or nothing; a fee waits for S4's money),
--     the smallest class and when it is checked, how many places one person may hold, whether a full session keeps a
--     waiting list, until when a freed place goes to the first waiting person and how long an offer is held.
--   * session_rule_versions: the rules of a service as one immutable version; a changed rule makes a new version and never
--     changes a booking made before. A booking stores its rule version and the cancellation deadline computed from it.
--   * session_requests: one booking or cancelling request, once (the place claim's shape: request id, digest, outcome); the
--     same request with another payload is refused, the same booking under another request id is refused by the one live
--     booking per person and session (S1).
--   * book_session_once: the person themselves (makeReservations), or whoever books for others (manageReservations) or
--     manages the services, for a local customer too; an assistant's delegation is refused here. Under the person's lock
--     then the session's:
--     a scheduled session whose booking window is open, a place left (live bookings under the capacity), no overlapping
--     session of the same person, fewer places held than the rule allows. With session passes on, what pays is taken in the
--     same transaction (S4.A's session_entitlement_take): nothing to take refuses and books nothing. With them off, only a
--     session offered free is bookable: a priced session is never booked as a future debt. A full session puts the person
--     on its waiting list where the rule keeps one (waiting consumes nothing).
--   * book_course_once: a course's every session for one person, or none (one full occurrence refuses all), enrolled once.
--   * cancel_session_booking: before the stored deadline the cancellation is in time and what paid comes back; after it,
--     the rule the booking was made under decides (credit: the use stays spent; nothing: it comes back). A waiting entry
--     leaves the list. A freed place goes to the first waiting person in the same transaction, judged again; with nothing
--     to pay for it, the place is held for them for the rule's time (an offer they accept by booking) and they are told.
--   * session_notices: what a person is told (a place held for them, a session called off), once, in the transaction that
--     made it true; S10 delivers them.
--   * session_offers_tick (every minute): a lapsed offer is let go and the place goes to the next person waiting; at its
--     check time a session below its smallest class is called off, what paid comes back, each person is told once.
-- Refusals: DKO08 a booking is refused (reason: not_open, closed, full, waiting_closed, too_many, clash, not_bookable,
-- payment_needed, not_allowed, offer_expired); DKO09 a cancellation is refused (reason: unknown); DKO10 a request id already holds another
-- request; DKO03 nothing pays for the session (S4.A); DKN01 the feature is off.

-- ── 1. the rules ───────────────────────────────────────────────────────────────────────────────────────────────────
-- BEGIN GENERATED SEED (dart run tool/build_settings_seed.dart)
insert into public.setting_definitions
  (key, type, default_value, min_value, max_value, unit, group_key, scopes,
   edit_permission, floor_value, editable, choices, source, note)
values
('sessions.booking_closes_minutes', 'int', '0'::jsonb, 0, 10080, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'How many minutes before a session its booking closes. 0 keeps it open until the start.'),
('sessions.booking_opens_days', 'int', '14'::jsonb, 0, 365, 'days', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'How many days before a session it can be booked.'),
('sessions.cancel_deadline_hours', 'int', '12'::jsonb, 0, 720, 'hours', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'Until how many hours before a session a booking is cancelled in time. A booking keeps the deadline it was made under.'),
('sessions.late_cancel_cost', 'enum', '"credit"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["credit","nothing"]'::jsonb, 'session booking (#3632)', 'What a late cancellation costs: credit = the session the booking used stays spent; nothing = it comes back.'),
('sessions.max_places_per_person', 'int', '0'::jsonb, 0, 100, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'How many sessions to come one person may hold at a time. 0 sets no limit.'),
('sessions.min_participants', 'int', '0'::jsonb, 0, 1000, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'The smallest number of participants a session is held for. 0 holds every session.'),
('sessions.min_participants_check_hours', 'int', '2'::jsonb, 0, 168, 'hours', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'How many hours before a session its number of participants is checked against the smallest class.'),
('sessions.no_show_cost', 'enum', '"credit"'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, '["credit","nothing"]'::jsonb, 'session booking (#3632)', 'What a booking nobody came to costs: credit = the session it used stays spent; nothing = it comes back.'),
('sessions.offer_hold_minutes', 'int', '30'::jsonb, 5, 1440, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'How long a place offered to a waiting person who must act is held for them.'),
('sessions.waiting_list', 'bool', 'true'::jsonb, null, null, '', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'Whether a full session keeps a waiting list.'),
('sessions.waiting_promote_until_minutes', 'int', '60'::jsonb, 0, 10080, 'minutes', 'business', array['workspace'], 'workspaceSettings', null, true, null, 'session booking (#3632)', 'Until how many minutes before a session a freed place goes to the first person waiting; after that nobody is moved in without asking.')
on conflict (key) do nothing;
-- END GENERATED SEED

-- audience: all row readers (a service's booking rules are as readable as its duration)
alter table public.services
  add column if not exists session_opens_days int check (session_opens_days between 0 and 365),
  add column if not exists session_closes_minutes int check (session_closes_minutes between 0 and 10080),
  add column if not exists session_cancel_hours int check (session_cancel_hours between 0 and 720),
  add column if not exists session_late_cost text check (session_late_cost in ('credit', 'nothing')),
  add column if not exists session_no_show_cost text check (session_no_show_cost in ('credit', 'nothing')),
  add column if not exists session_min_participants int check (session_min_participants between 0 and 1000),
  add column if not exists session_max_places int check (session_max_places between 0 and 100),
  add column if not exists session_waiting_list boolean,
  add column if not exists session_promote_until_minutes int check (session_promote_until_minutes between 0 and 10080);
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that services has new columns
alter function public.system_columns_stamp() cost 100;

-- The rules a service's session is booked under: the service's own value, else the business's, else the product's.
create or replace function public.session_booking_rules(p_workspace_id uuid, p_service_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object(
    'opens_days', coalesce(s.session_opens_days, (public.setting_value(p_workspace_id, 'sessions.booking_opens_days') #>> '{}')::int),
    'closes_minutes', coalesce(s.session_closes_minutes, (public.setting_value(p_workspace_id, 'sessions.booking_closes_minutes') #>> '{}')::int),
    'cancel_hours', coalesce(s.session_cancel_hours, (public.setting_value(p_workspace_id, 'sessions.cancel_deadline_hours') #>> '{}')::int),
    'late_cost', coalesce(s.session_late_cost, public.setting_value(p_workspace_id, 'sessions.late_cancel_cost') #>> '{}'),
    'no_show_cost', coalesce(s.session_no_show_cost, public.setting_value(p_workspace_id, 'sessions.no_show_cost') #>> '{}'),
    'min_participants', coalesce(s.session_min_participants, (public.setting_value(p_workspace_id, 'sessions.min_participants') #>> '{}')::int),
    'min_check_hours', (public.setting_value(p_workspace_id, 'sessions.min_participants_check_hours') #>> '{}')::int,
    'max_places', coalesce(s.session_max_places, (public.setting_value(p_workspace_id, 'sessions.max_places_per_person') #>> '{}')::int),
    'waiting_list', coalesce(s.session_waiting_list, (public.setting_value(p_workspace_id, 'sessions.waiting_list') #>> '{}')::boolean),
    'promote_until_minutes', coalesce(s.session_promote_until_minutes, (public.setting_value(p_workspace_id, 'sessions.waiting_promote_until_minutes') #>> '{}')::int),
    'offer_hold_minutes', (public.setting_value(p_workspace_id, 'sessions.offer_hold_minutes') #>> '{}')::int)
  from public.services s where s.workspace_id = p_workspace_id and s.id = p_service_id
$fn$;
-- read by the booking commands only: a caller reads a service's rules through its own business's settings and services
revoke execute on function public.session_booking_rules(uuid, uuid) from public, anon, authenticated;

-- ── 2. the rule versions ───────────────────────────────────────────────────────────────────────────────────────────
create table public.session_rule_versions (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  service_id uuid not null,
  version int not null check (version >= 1),
  rules jsonb not null,
  unique (workspace_id, service_id, version),
  unique (workspace_id, id),
  foreign key (workspace_id, service_id) references public.services (workspace_id, id)
);
select public.ensure_system_columns('session_rule_versions');
select public.ensure_table_guards('public.session_rule_versions', array['manageServices']);

-- The version of [service]'s rules as they are now: the last one when it says the same, else a new one.
create or replace function public.session_rule_version(p_workspace_id uuid, p_service_id uuid)
returns public.session_rule_versions language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_rules jsonb := public.session_booking_rules(p_workspace_id, p_service_id);
  v_last public.session_rule_versions;
begin
  perform pg_advisory_xact_lock(hashtextextended('session_rules:' || p_service_id::text, 0));
  select * into v_last from public.session_rule_versions r
   where r.workspace_id = p_workspace_id and r.service_id = p_service_id order by r.version desc limit 1;
  if v_last.id is not null and v_last.rules = v_rules then
    return v_last;
  end if;
  insert into public.session_rule_versions (workspace_id, service_id, version, rules)
  values (p_workspace_id, p_service_id, coalesce(v_last.version, 0) + 1, v_rules)
  returning * into v_last;
  return v_last;
end;
$fn$;
revoke execute on function public.session_rule_version(uuid, uuid) from public, anon, authenticated;

-- ── 3. once only ───────────────────────────────────────────────────────────────────────────────────────────────────
create table public.session_requests (
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  request_id uuid not null,
  operation text not null check (operation in ('book', 'cancel')),
  digest text not null,
  outcome jsonb,
  primary key (workspace_id, request_id)
);
select public.ensure_system_columns('session_requests');
select public.ensure_table_guards('public.session_requests', array['manageServices']);

-- The answer a request already has, or null to go on; the same request id with another payload is refused.
create or replace function public.session_request_begin(p_workspace_id uuid, p_request_id uuid, p_operation text, p_digest text)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_r public.session_requests;
begin
  insert into public.session_requests (workspace_id, request_id, operation, digest)
  values (p_workspace_id, p_request_id, p_operation, p_digest)
  on conflict (workspace_id, request_id) do nothing;
  select * into v_r from public.session_requests r
   where r.workspace_id = p_workspace_id and r.request_id = p_request_id for update;
  if v_r.operation <> p_operation or v_r.digest <> p_digest then
    perform public.refuse('DKO10', null, 'this request id already holds another request');
  end if;
  return v_r.outcome || case when v_r.outcome is null then null else '{"replayed": true}'::jsonb end;
end;
$fn$;
revoke execute on function public.session_request_begin(uuid, uuid, text, text) from public, anon, authenticated;

create or replace function public.session_request_end(p_workspace_id uuid, p_request_id uuid, p_outcome jsonb)
returns jsonb language sql volatile security definer set search_path = public as $fn$
  update public.session_requests set outcome = p_outcome
   where workspace_id = p_workspace_id and request_id = p_request_id
  returning outcome
$fn$;
revoke execute on function public.session_request_end(uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 4. who may book for whom ───────────────────────────────────────────────────────────────────────────────────────
-- The person themselves (their own member row, makeReservations), or whoever books for others or manages the services,
-- for any person of the business (an accountless local customer included). An assistant's delegation is refused here.
create or replace function public.session_may_act_for(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated()
     -- the person booked for is a member of the business now: one who left is booked by nobody
     and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                  and m.status = 'active')
     and (public.has_permission(p_workspace_id, 'manageReservations')
          or public.has_permission(p_workspace_id, 'manageServices')
          or (public.has_permission(p_workspace_id, 'makeReservations')
              and exists (select 1 from public.members m where m.workspace_id = p_workspace_id and m.id = p_member_id
                                                           and m.user_id = auth.uid())))
$fn$;
revoke execute on function public.session_may_act_for(uuid, uuid) from public, anon, authenticated;

-- ── 5. the notices a person is sent ─────────────────────────────────────────────────────────────────────────────────
-- One row per thing to tell, written in the transaction that made it true; S10 delivers them. A notice is never what
-- makes a booking: a failed delivery replays nothing.
create table public.session_notices (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  kind text not null check (kind in ('session_place_offered', 'session_called_off')),
  booking_id uuid not null,
  session_id uuid not null,
  member_id uuid not null,
  -- what makes this notice one: an offer by its hold time, a call-off by its session
  occasion text not null,
  delivered_at timestamptz,
  unique (workspace_id, booking_id, kind, occasion),
  foreign key (workspace_id, booking_id) references public.session_bookings (workspace_id, id),
  foreign key (workspace_id, session_id) references public.sessions (workspace_id, id),
  foreign key (workspace_id, member_id) references public.members (workspace_id, id)
);
select public.ensure_system_columns('session_notices');
select public.ensure_table_guards('public.session_notices', array['manageServices']);
create policy session_notices_own on public.session_notices for select to authenticated
  using (member_id in (select m.id from public.members m where m.user_id = (select auth.uid())));

create or replace function public.session_notice(p_b public.session_bookings, p_kind text, p_occasion text)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion)
  values (p_b.workspace_id, p_kind, p_b.id, p_b.session_id, p_b.member_id, p_occasion)
  on conflict (workspace_id, booking_id, kind, occasion) do nothing
$fn$;
revoke execute on function public.session_notice(public.session_bookings, text, text) from public, anon, authenticated;

-- ── 6. booking ─────────────────────────────────────────────────────────────────────────────────────────────────────
-- One place for [member] in [session], under the person's lock then the session's (the caller holds neither): the
-- rules, then a place, a place held for them (an offer they accept), or the waiting list where [may_wait] and the rule
-- keeps one. What pays is taken in the same transaction. A refusal raises and leaves nothing behind.
create or replace function public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid, p_may_wait boolean)
returns public.session_bookings language plpgsql volatile security definer set search_path = public as $fn$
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
  if now() < v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int) then
    perform public.refuse('DKO08', jsonb_build_object('reason', 'not_open',
      'opens_at', v_s.starts_at - make_interval(days => (v_rules ->> 'opens_days')::int)), 'booking is not open yet');
  end if;
  if now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'closes_minutes')::int) then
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
  select count(*)::int into v_live from public.session_bookings b
   where b.workspace_id = p_workspace_id and b.session_id = v_s.id and b.state in ('booked', 'held', 'offered');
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
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean) from public, anon, authenticated;

create or replace function public.book_session_once(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_session_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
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
revoke execute on function public.book_session_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.book_session_once(uuid, uuid, uuid, uuid) to authenticated;

-- A course: every session of the series booked for [member], or none (one full or refused occurrence refuses all), and
-- the person enrolled once.
create or replace function public.book_course_once(p_workspace_id uuid, p_request_id uuid, p_series_id uuid, p_member_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_enrolment uuid;
  v_session uuid;
  v_b public.session_bookings;
  v_count int := 0;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  if p_request_id is null or p_series_id is null or p_member_id is null
     or not public.session_may_act_for(p_workspace_id, p_member_id) then
    perform public.refuse('DKO08', '{"reason": "not_allowed"}'::jsonb, 'not allowed to book for this person');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), 'course', p_series_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  insert into public.session_enrolments (workspace_id, course_series_id, member_id)
  values (p_workspace_id, p_series_id, p_member_id) returning id into v_enrolment;
  -- the occurrences in a fixed order: two enrolments into one course lock them the same way
  for v_session in select s.id from public.sessions s
                    where s.workspace_id = p_workspace_id and s.course_series_id = p_series_id and s.state = 'scheduled'
                    order by s.starts_at, s.id
  loop
    v_b := public.session_book_core(p_workspace_id, v_session, p_member_id, false);
    update public.session_bookings set enrolment_id = v_enrolment where id = v_b.id;
    v_count := v_count + 1;
  end loop;
  if v_count = 0 then
    perform public.refuse('DKO08', '{"reason": "not_bookable"}'::jsonb, 'this course has no session to book');
  end if;
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('enrolment_id', v_enrolment,
    'sessions', v_count, 'replayed', false));
end;
$fn$;
revoke execute on function public.book_course_once(uuid, uuid, uuid, uuid) from public, anon;
grant execute on function public.book_course_once(uuid, uuid, uuid, uuid) to authenticated;

-- ── 7. cancelling, and the freed place ─────────────────────────────────────────────────────────────────────────────
-- The first waiting person of [session] takes a freed place while the rule still moves people in, judged again. With
-- what pays to take and nothing to take, the place is held for them for the rule's time and they are told once: a place
-- is never sold without the person's act. The caller holds the session's lock. Returns the booking moved, or null.
create or replace function public.session_promote_first(p_workspace_id uuid, p_session_id uuid)
returns uuid language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_rules jsonb;
  v_w public.session_bookings;
begin
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = p_session_id;
  v_rules := public.session_booking_rules(p_workspace_id, v_s.service_id);
  if v_s.state <> 'scheduled'
     or now() >= v_s.starts_at - make_interval(mins => (v_rules ->> 'promote_until_minutes')::int)
     or (select count(*) from public.session_bookings b where b.session_id = v_s.id and b.state in ('booked', 'held', 'offered'))
        >= v_s.capacity then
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
$fn$;
revoke execute on function public.session_promote_first(uuid, uuid) from public, anon, authenticated;

create or replace function public.cancel_session_booking(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_s public.sessions;
  v_rules jsonb;
  v_late boolean;
  v_me uuid;
  v_promoted uuid;
begin
  if not public.feature_effective(p_workspace_id, 'sessions') then
    perform public.refuse('DKN01', null, 'the sessions are off');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or v_b.id is null or not public.session_may_act_for(p_workspace_id, v_b.member_id) then
    perform public.refuse('DKO09', '{"reason": "unknown"}'::jsonb, 'no such booking');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'cancel', md5(concat_ws('|', auth.uid(), p_booking_id)));
  if v_done is not null then
    return v_done;
  end if;
  -- the person's lock, then the session's, then the booking: the order every booking command takes
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  select * into v_s from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  select * into v_b from public.session_bookings b where b.id = p_booking_id for update;
  if v_b.state = 'cancelled' then
    -- cancelled already, by another request: the same answer, nothing given back twice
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
  -- what paid comes back in time, and late only where the rule the booking was made under says nothing is kept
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
revoke execute on function public.cancel_session_booking(uuid, uuid, uuid) from public, anon;
grant execute on function public.cancel_session_booking(uuid, uuid, uuid) to authenticated;

-- ── 8. the job: offers that lapsed, classes below their smallest number ─────────────────────────────────────────────
-- On the server's clock, each session under its own lock: a lapsed offer is let go and the place goes to the next person
-- waiting; at its check time a session with fewer participants than its smallest class is called off, what paid every
-- booking comes back, each person is told once. Run again, it finds nothing more to do.
create or replace function public.session_offers_tick()
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_s public.sessions;
  v_b public.session_bookings;
  v_rules jsonb;
  v_lapsed int := 0;
  v_called int := 0;
begin
  for v_s in select s.* from public.sessions s
              where s.state = 'scheduled'
                and exists (select 1 from public.session_bookings b where b.session_id = s.id and b.state = 'offered'
                                                                      and b.offered_until <= now())
              order by s.id
  loop
    perform 1 from public.sessions s where s.id = v_s.id for update;
    for v_b in select * from public.session_bookings b
                where b.session_id = v_s.id and b.state = 'offered' and b.offered_until <= now() for update
    loop
      update public.session_bookings
         set state = 'cancelled', offered_until = null, cancelled_at = now(), cancelled_late = false
       where id = v_b.id;
      v_lapsed := v_lapsed + 1;
      perform public.session_promote_first(v_s.workspace_id, v_s.id);
    end loop;
  end loop;
  for v_s in select s.* from public.sessions s where s.state = 'scheduled' and s.starts_at > now() order by s.id
  loop
    v_rules := public.session_booking_rules(v_s.workspace_id, v_s.service_id);
    continue when (v_rules ->> 'min_participants')::int = 0
               or now() < v_s.starts_at - make_interval(hours => (v_rules ->> 'min_check_hours')::int);
    select * into v_s from public.sessions s where s.id = v_s.id for update;
    continue when v_s.state <> 'scheduled'
               or (select count(*) from public.session_bookings b where b.session_id = v_s.id and b.state in ('booked', 'held'))
                  >= (v_rules ->> 'min_participants')::int;
    update public.sessions set state = 'cancelled', state_reason = 'below_minimum' where id = v_s.id;
    for v_b in select * from public.session_bookings b
                where b.session_id = v_s.id and b.state <> 'cancelled' for update
    loop
      update public.session_bookings
         set state = 'cancelled', waiting_position = null, offered_until = null, held_until = null,
             cancelled_at = now(), cancelled_late = false
       where id = v_b.id;
      perform public.session_entitlement_give_back(v_s.workspace_id, v_b.id);
      perform public.session_notice(v_b, 'session_called_off', v_s.id::text);
    end loop;
    v_called := v_called + 1;
  end loop;
  return jsonb_build_object('offers_lapsed', v_lapsed, 'sessions_called_off', v_called);
end;
$fn$;
revoke execute on function public.session_offers_tick() from public, anon, authenticated;
grant execute on function public.session_offers_tick() to service_role;

do $cron$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.unschedule('deskilo-session-offers')
      where exists (select 1 from cron.job where jobname = 'deskilo-session-offers');
    perform cron.schedule('deskilo-session-offers', '* * * * *', $job$select public.session_offers_tick()$job$);
  else
    raise notice 'pg_cron unavailable: an operator runs session_offers_tick() instead';
  end if;
end
$cron$;

-- ── 9. the export writes the rules, the requests and the notices whole, to whoever manages the services ──
-- BEGIN EXPORT TABLE ROWS (one row per table the export writes whole; a new table is appended)
insert into public.export_tables (table_name, required_permission) values
('session_rule_versions', 'manageServices'),
('session_requests', 'manageServices'),
('session_notices', 'manageServices');
-- END EXPORT TABLE ROWS

notify pgrst, 'reload schema';
select public.set_deskilo_schema_version(1078);
