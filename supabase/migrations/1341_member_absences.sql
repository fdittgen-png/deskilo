-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table, one event type with its validation policy row, one feature that is off; three functions restated or patched whose
--  answers change only once an absence is recorded. An app of the last release reads the new event type as unknown)
--
-- A person's absence, asked for or urgent.
--
--   * member_absences: from when to when a member is away, and why in one word. Asked for, it waits for the decision of the
--     event type member_absence; reported, it is in force at once and has no end, only the day it is looked at again.
--   * Approved or in force, it is time away of the person's practitioner (session_practitioner_away), so their open hours and
--     the appointments offered follow. Nothing planned is changed by it: absence_sessions_v1 lists what it touches.
--   * session_exception_save refuses a date moved to, or a person put onto, a time they are away: DKO02, practitioner_away.
--   * The kind stands in member_absences and in nothing made from it. absence_kind_v1 decides who is answered.
--
-- Refusals: DKN01 the feature off, an assistant, or no member; DKO19 with a reason: unknown, kind, dates, part, past, no_hours,
-- asked, begun, not_begun, over, earlier, state; DKO02 class_assigned when a class was given to the person while their
-- absence was being approved; DKG11 no request id, DKG30 a request id used for something else.
--
-- Locks are taken in one order: the request, the timetable of the business, the practitioner, the absence.

-- ── the event type and its rule ─────────────────────────────────────────────────────────────────────────────────────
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
    if position(quote_literal('member_absence') in v_def) = 0 then
      execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
      execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
        || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, 'member_absence'));
    end if;
  end loop;
end
$types$;

-- whoever manages the members reads the requests, and whoever the policy names
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('member_absence', true, '{manageMembers}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- the domain is never ungoverned: one validation by an owner or an administrator, seeded where a business has no rule
insert into public.validation_policies
  (workspace_id, event_type, required_count, admins_may_validate, owner_required, validator_scope, sequential)
select w.id, 'member_absence', 1, true, false, 'admins', false
  from public.workspaces w
 where not exists (select 1 from public.validation_policies p
                    where p.workspace_id = w.id and p.event_type = 'member_absence');

-- one open request per absence: the absence itself, or more days of it
create unique index if not exists events_member_absence_pending on public.events ((payload ->> 'absence_id'))
  where type = 'member_absence' and status = 'pending';

-- restates 1304
create or replace function public.request_withdrawable(p_type text, p_payload jsonb)
returns boolean language sql immutable set search_path = public as $fn$
  select p_type in ('commitment_variance', 'expense_repartition', 'invoice_issue', 'invoice_void', 'invoice_writeoff',
                    'lease_change', 'matrix_change', 'member_absence', 'payment', 'payment_terms_change', 'price_negotiation',
                    'quota', 'refund', 'reservation_delete', 'role_change', 'service_charge', 'session_late_check_in',
                    'session_substitute', 'usage_correction', 'usage_record_delete')
      or (p_type in ('member_status_change', 'subscription_change') and not p_payload ? 'change_id');
$fn$;
revoke execute on function public.request_withdrawable(text, jsonb) from public, anon, authenticated;

alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation', 'withdraw_event', 'stuck_decisions',
                       'absence_request', 'absence_withdraw', 'absence_report', 'absence_extend', 'absence_return'));

-- ── the record ──────────────────────────────────────────────────────────────────────────────────────────────────────

create table public.member_absences (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces (id) on delete cascade,
  member_id uuid not null references public.members (id) on delete cascade,
  kind text not null check (kind in ('leave', 'sick', 'other')),
  state text not null check (state in ('requested', 'approved', 'declined', 'withdrawn', 'in_force', 'ended')),
  -- half-open, so a class that begins when the absence ends is not touched; beside them the days on the business's calendar
  starts_at timestamptz not null,
  ends_at timestamptz,
  first_day date not null,
  last_day date,
  -- the day an absence without an end is looked at again
  review_on date,
  asked_by uuid references public.members (id) on delete set null,
  event_id uuid references public.events (id) on delete set null,
  unique (workspace_id, id),
  constraint member_absences_order check (ends_at >= starts_at and last_day >= first_day),
  constraint member_absences_open check ((state = 'in_force') = (ends_at is null) and (ends_at is null) = (last_day is null)
                                         and (ends_at is null) = (review_on is not null))
);
select public.ensure_system_columns('member_absences');
create index member_absences_member on public.member_absences (member_id, starts_at);
create index member_absences_workspace on public.member_absences (workspace_id, starts_at);
-- no client reads the table: absences_v1 and absence_kind_v1 answer
select public.ensure_table_guards('public.member_absences', array['manageMembers']);
revoke all on public.member_absences from anon, authenticated;

-- BEGIN PERSONAL EXPORT ROWS (one row per table a person's own export reads whole; a new table is appended)
insert into public.personal_export_tables (export_key, table_name, person_column, scope) values
('member_absences', 'member_absences', 'member_id', 'member_in_workspace');
-- END PERSONAL EXPORT ROWS

-- ── the person's hours, and when they are away ──────────────────────────────────────────────────────────────────────

-- The hours of a practitioner on [day], a calendar day of the business: the weekly ones and the dated ones, less what is
-- marked as not available and, with [p_less_away], less the time they are away. A closure day has none.
create function public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date, p_less_away boolean)
returns tstzmultirange language plpgsql stable security definer set search_path = public as $fn$
declare
  v_zone text;
  v_open tstzmultirange := '{}';
  v_shut tstzmultirange := '{}';
  v_from timestamptz;
  v_to timestamptz;
  h record;
begin
  if exists (select 1 from public.closure_days c where c.workspace_id = p_workspace_id and c.day = p_day) then
    return '{}';
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  -- the weekly pattern and the dated exceptions; what is not available is taken out of what is
  for h in
    select x.starts, x.ends, x.available from public.session_practitioner_hours x
     where x.workspace_id = p_workspace_id and x.practitioner_id = p_practitioner_id
       and (x.on_date = p_day or x.weekday = extract(isodow from p_day)::int)
  loop
    v_from := (public.session_wall_instant(p_day, h.starts, v_zone, 'earlier')).instant;
    v_to := (public.session_wall_instant(p_day, h.ends, v_zone, 'later')).instant;
    -- on the day the clocks go forward, hours that lie inside the skipped hour come out empty or reversed
    if v_from < v_to then
      if h.available then
        v_open := v_open + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      else
        v_shut := v_shut + tstzmultirange(tstzrange(v_from, v_to, '[)'));
      end if;
    end if;
  end loop;
  v_open := v_open - v_shut;
  if isempty(v_open) or not p_less_away then
    return v_open;
  end if;
  -- the time away is asked once, from the first opening of the day to its last closing
  return v_open - public.session_practitioner_away(p_workspace_id, p_practitioner_id, range_merge(v_open));
end;
$fn$;
revoke execute on function public.session_practitioner_open(uuid, uuid, date, boolean) from public, anon, authenticated;

-- The open time of a practitioner on [day]: their hours, less the time away. What is already booked is not taken out: that is
-- session_practitioner_taken. Call it once per practitioner and day, not per start time.
-- restates 1263
create or replace function public.session_practitioner_open(p_workspace_id uuid, p_practitioner_id uuid, p_day date)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select public.session_practitioner_open(p_workspace_id, p_practitioner_id, p_day, true)
$fn$;
revoke execute on function public.session_practitioner_open(uuid, uuid, date) from public, anon, authenticated;

-- The parts of [span] in which this practitioner is away: the absences of their member that were approved or reported, up to
-- the end they had. Overlapping ones count once, so the end of one frees only what no other covers.
-- restates 1263
create or replace function public.session_practitioner_away(p_workspace_id uuid, p_practitioner_id uuid, p_span tstzrange)
returns tstzmultirange language sql stable security definer set search_path = public as $fn$
  select coalesce(range_agg(tstzrange(a.starts_at, a.ends_at, '[)') * p_span), '{}'::tstzmultirange)
    from public.session_practitioners p
    join public.member_absences a on a.workspace_id = p.workspace_id and a.member_id = p.member_id
   where p.workspace_id = p_workspace_id and p.id = p_practitioner_id
     and a.state in ('approved', 'in_force', 'ended') and tstzrange(a.starts_at, a.ends_at, '[)') && p_span
     and public.feature_effective(p_workspace_id, 'memberAbsences')
$fn$;
revoke execute on function public.session_practitioner_away(uuid, uuid, tstzrange) from public, anon, authenticated;

-- ── who acts, and who reads ─────────────────────────────────────────────────────────────────────────────────────────

-- The member who calls. Refused with the feature off, for an assistant and for somebody who is no member.
create function public.absence_caller(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := (select m.id from public.members m
                  where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active');
begin
  if v_me is null then
    perform public.refuse('DKN01', '{"reason": "member"}'::jsonb, 'not a member of this business');
  end if;
  if not public.feature_effective(p_workspace_id, 'memberAbsences') or public.mcp_is_delegated() then
    perform public.refuse('DKN01', null, 'the absences are off');
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.absence_caller(uuid) from public, anon, authenticated;

-- Whose absence a command is about: the caller's own when [p_member_id] is null, somebody else's with manageMembers.
create function public.absence_person(p_workspace_id uuid, p_me uuid, p_member_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
begin
  if coalesce(p_member_id, p_me) <> p_me
     and not (public.has_permission(p_workspace_id, 'manageMembers')
              and exists (select 1 from public.members m
                           where m.id = p_member_id and m.workspace_id = p_workspace_id and m.status = 'active')) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such person');
  end if;
  return coalesce(p_member_id, p_me);
end;
$fn$;
revoke execute on function public.absence_person(uuid, uuid, uuid) from public, anon, authenticated;

-- An absence the caller may act on: their own, or anybody's with manageMembers. Everybody else is told there is none.
create function public.absence_of(p_workspace_id uuid, p_me uuid, p_absence_id uuid)
returns public.member_absences language plpgsql stable security definer set search_path = public as $fn$
declare
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  if a.id is null or (a.member_id <> p_me and not public.has_permission(p_workspace_id, 'manageMembers')) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  return a;
end;
$fn$;
revoke execute on function public.absence_of(uuid, uuid, uuid) from public, anon, authenticated;

-- Whether member [p_me] may decide this absence by the policy of the business as it stands now. A report nobody was asked
-- about is judged as the request it would have been.
create function public.absence_decided_by(p_absence public.member_absences, p_me uuid)
returns boolean language plpgsql stable security definer set search_path = public as $fn$
declare
  e public.events := jsonb_populate_record(null::public.events, jsonb_build_object(
    'workspace_id', p_absence.workspace_id, 'type', 'member_absence', 'subject_member_id', p_absence.member_id,
    'actor_member_id', coalesce(p_absence.asked_by, p_absence.member_id)));
begin
  return exists (select 1 from public.request_deciders(e) d where d.member_id = p_me)
      or public.request_decided_alone(e, p_me)
      -- an owner whose rule lets them decide what they asked themselves
      or (e.actor_member_id = p_me and exists (select 1 from public.members m where m.id = p_me and m.is_owner)
          and coalesce((select vp.owner_may_self_validate
                          from public.effective_validation_policy(p_absence.workspace_id, 'member_absence') vp), false));
end;
$fn$;
revoke execute on function public.absence_decided_by(public.member_absences, uuid) from public, anon, authenticated;

-- What member [p_me] reads of an absence: 'whole' (its state and dates) for the person, whoever manages the members and
-- whoever decides it; 'interval' (only that the person is not available) for whoever plans the sessions, once it takes
-- time; null for everybody else. The kind is in neither: absence_kind_v1.
create function public.absence_reader(p_absence public.member_absences, p_me uuid)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when p_absence.member_id = p_me or public.member_has_permission(p_me, 'manageMembers')
         or public.absence_decided_by(p_absence, p_me) then 'whole'
    when p_absence.state in ('approved', 'in_force', 'ended') and public.member_has_permission(p_me, 'manageServices') then 'interval'
  end
$fn$;
revoke execute on function public.absence_reader(public.member_absences, uuid) from public, anon, authenticated;

-- ── what the commands work out ──────────────────────────────────────────────────────────────────────────────────────

-- The instant at which half of the person's own hours of [day] are over; null on a day without hours. Their other absences do
-- not count: half a day is the same half whatever else was asked.
create function public.absence_midday(p_workspace_id uuid, p_member_id uuid, p_day date)
returns timestamptz language plpgsql stable security definer set search_path = public as $fn$
declare
  v_left interval;
  v_hours tstzmultirange;
  r tstzrange;
begin
  select public.session_practitioner_open(p_workspace_id, p.id, p_day, false) into v_hours
    from public.session_practitioners p
   where p.workspace_id = p_workspace_id and p.member_id = p_member_id and p.retired_at is null;
  select sum(upper(u) - lower(u)) / 2 into v_left from unnest(v_hours) u;
  for r in select u from unnest(v_hours) u order by lower(u) loop
    if upper(r) - lower(r) >= v_left then
      return lower(r) + v_left;
    end if;
    v_left := v_left - (upper(r) - lower(r));
  end loop;
  return null;
end;
$fn$;
revoke execute on function public.absence_midday(uuid, uuid, date) from public, anon, authenticated;

-- The first day after [day] on which the business is open: one of its open weekdays and no closure day. The next day when it
-- is closed for a year.
create function public.absence_next_open_day(p_workspace_id uuid, p_day date)
returns date language sql stable security definer set search_path = public as $fn$
  select coalesce((
    select d.day from public.workspaces w cross join lateral (select p_day + n as day from generate_series(1, 366) n) d
     where w.id = p_workspace_id
       and extract(isodow from d.day)::int in (select x::int from jsonb_array_elements_text(
             coalesce(w.booking_rules -> 'open_weekdays', '[1, 2, 3, 4, 5]'::jsonb)) x)
       and not exists (select 1 from public.closure_days c where c.workspace_id = w.id and c.day = d.day)
     order by d.day limit 1), p_day + 1)
$fn$;
revoke execute on function public.absence_next_open_day(uuid, date) from public, anon, authenticated;

-- The sessions still to come or under way that member [p_member_id] leads over [span], in any role. None without the sessions.
create function public.absence_leads(p_workspace_id uuid, p_member_id uuid, p_span tstzrange)
returns table (session_id uuid, practitioner_id uuid, role text, "position" int)
language sql stable security definer set search_path = public as $fn$
  select s.id, l.practitioner_id, l.role, l.position
    from public.session_practitioners p
    join public.session_leaders l on l.practitioner_id = p.id
    join public.sessions s on s.id = l.session_id
   where p.workspace_id = p_workspace_id and p.member_id = p_member_id
     and s.state in ('scheduled', 'held_for_payment') and s.ends_at > now()
     and tstzrange(s.starts_at, s.ends_at, '[)') && p_span
     and public.feature_effective(p_workspace_id, 'sessions')
$fn$;
revoke execute on function public.absence_leads(uuid, uuid, tstzrange) from public, anon, authenticated;

-- A command's answer, kept for its replay: the absence without its kind.
create function public.absence_answer(p_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('absence_id', a.id, 'member_id', a.member_id, 'state', a.state, 'starts_at', a.starts_at,
                            'ends_at', a.ends_at, 'first_day', a.first_day, 'last_day', a.last_day, 'review_on', a.review_on,
                            'event_id', (select e.id from public.events e where e.type = 'member_absence' and e.status = 'pending'
                                            and e.payload ->> 'absence_id' = a.id::text), 'replayed', false)
    from public.member_absences a where a.id = p_id
$fn$;
revoke execute on function public.absence_answer(uuid) from public, anon, authenticated;

-- A replayed answer, when the request sent again names the kind the first one kept; the digest of a request does not hold it.
create function public.absence_replay(p_done jsonb, p_kind text)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
begin
  if (select a.kind from public.member_absences a where a.id = (p_done ->> 'absence_id')::uuid) is distinct from p_kind then
    perform public.refuse('DKG30', null, 'this request id already holds another request');
  end if;
  return p_done;
end;
$fn$;
revoke execute on function public.absence_replay(jsonb, text) from public, anon, authenticated;

-- Asks for the decision of an absence, up to [p_ends_at]: the whole of it, or more days of one that was approved.
create function public.absence_ask(p_absence public.member_absences, p_me uuid, p_last_day date, p_ends_at timestamptz)
returns void language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_event uuid;
begin
  insert into public.events (workspace_id, type, action, actor_member_id, subject_member_id, payload, status)
  values (p_absence.workspace_id, 'member_absence', 'submitted', p_me, p_absence.member_id,
          jsonb_build_object('absence_id', p_absence.id, 'starts_at', p_absence.starts_at, 'ends_at', p_ends_at,
                             'first_day', p_absence.first_day, 'last_day', p_last_day, 'extends', p_absence.state = 'approved'),
          'pending')
  on conflict ((payload ->> 'absence_id')) where type = 'member_absence' and status = 'pending' do nothing
  returning id into v_event;
  if v_event is null then
    perform public.refuse('DKO19', '{"reason": "asked"}'::jsonb, 'more days of this absence are already asked for');
  end if;
  update public.member_absences set event_id = v_event where id = p_absence.id;
end;
$fn$;
revoke execute on function public.absence_ask(public.member_absences, uuid, date, timestamptz) from public, anon, authenticated;

-- Takes back the open request of an absence, if it has one; events_member_absence then follows it.
create function public.absence_unask(p_absence_id uuid, p_me uuid)
returns void language sql volatile security definer set search_path = public as $fn$
  update public.events set status = 'withdrawn', decided_at = now(), payload = payload || jsonb_build_object('withdrawn_by', p_me)
   where type = 'member_absence' and status = 'pending' and payload ->> 'absence_id' = p_absence_id::text
$fn$;
revoke execute on function public.absence_unask(uuid, uuid) from public, anon, authenticated;

-- ── the commands ────────────────────────────────────────────────────────────────────────────────────────────────────

-- Asks for time off from [p_first_day] to [p_last_day], whole days, or the [p_part] 'morning' or 'afternoon' of one day.
create function public.absence_request_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_first_day date,
                                          p_last_day date, p_part text default 'day', p_member_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_person uuid := public.absence_person(p_workspace_id, v_me, p_member_id);
  v_zone text;
  v_done jsonb;
  v_middle timestamptz;
  a public.member_absences;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_request',
    md5(concat_ws('|', v_me, v_person, coalesce(p_first_day::text, '-'), coalesce(p_last_day::text, '-'), coalesce(p_part, '-'))));
  if v_done is not null then
    return public.absence_replay(v_done, p_kind);
  end if;
  if p_kind is null or p_kind not in ('leave', 'sick', 'other') then
    perform public.refuse('DKO19', '{"reason": "kind"}'::jsonb, 'an absence is leave, sick or other');
  end if;
  if p_part is null or p_part not in ('day', 'morning', 'afternoon') or (p_part <> 'day' and p_first_day <> p_last_day) then
    perform public.refuse('DKO19', '{"reason": "part"}'::jsonb, 'whole days, or the morning or the afternoon of one');
  end if;
  if p_first_day is null or p_last_day is null or p_last_day < p_first_day then
    perform public.refuse('DKO19', '{"reason": "dates"}'::jsonb, 'an absence has a first and a last day');
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  a.starts_at := p_first_day::timestamp at time zone v_zone;
  a.ends_at := (p_last_day + 1)::timestamp at time zone v_zone;
  if p_part <> 'day' then
    v_middle := public.absence_midday(p_workspace_id, v_person, p_first_day);
    if v_middle is null then
      perform public.refuse('DKO19', '{"reason": "no_hours"}'::jsonb, 'a day without hours has no half');
    elsif p_part = 'morning' then
      a.ends_at := v_middle;
    else
      a.starts_at := v_middle;
    end if;
  end if;
  if a.ends_at <= now() then
    perform public.refuse('DKO19', '{"reason": "past"}'::jsonb, 'this time is over');
  end if;
  insert into public.member_absences (workspace_id, member_id, kind, state, starts_at, ends_at, first_day, last_day, asked_by)
  values (p_workspace_id, v_person, p_kind, 'requested', a.starts_at, a.ends_at, p_first_day, p_last_day, v_me)
  returning * into a;
  perform public.absence_ask(a, v_me, a.last_day, a.ends_at);
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$fn$;
revoke execute on function public.absence_request_v1(uuid, uuid, text, date, date, text, uuid) from public, anon;
grant execute on function public.absence_request_v1(uuid, uuid, text, date, date, text, uuid) to authenticated;

-- Reports an urgent absence: in force from now, without an end, looked at again on the next open day.
create function public.absence_report_v1(p_workspace_id uuid, p_request_id uuid, p_kind text, p_member_id uuid default null)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_person uuid := public.absence_person(p_workspace_id, v_me, p_member_id);
  v_done jsonb;
  v_today date;
  v_id uuid;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_report', md5(concat_ws('|', v_me, v_person)));
  if v_done is not null then
    return public.absence_replay(v_done, p_kind);
  end if;
  if p_kind is null or p_kind not in ('leave', 'sick', 'other') then
    perform public.refuse('DKO19', '{"reason": "kind"}'::jsonb, 'an absence is leave, sick or other');
  end if;
  perform public.session_timetable_lock(p_workspace_id);
  select (now() at time zone w.timezone)::date into v_today from public.workspaces w where w.id = p_workspace_id;
  insert into public.member_absences (workspace_id, member_id, kind, state, starts_at, first_day, review_on, asked_by)
  values (p_workspace_id, v_person, p_kind, 'in_force', now(), v_today,
          public.absence_next_open_day(p_workspace_id, v_today), v_me)
  returning id into v_id;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(v_id));
end;
$fn$;
revoke execute on function public.absence_report_v1(uuid, uuid, text, uuid) from public, anon;
grant execute on function public.absence_report_v1(uuid, uuid, text, uuid) to authenticated;

-- Takes back an absence that has not begun: a request with its open decision, or an approved one.
create function public.absence_withdraw_v1(p_workspace_id uuid, p_request_id uuid, p_absence_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences := public.absence_of(p_workspace_id, v_me, p_absence_id);
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_withdraw', md5(concat_ws('|', v_me, p_absence_id)));
  if v_done is not null then
    return v_done;
  end if;
  perform public.absence_unask(a.id, v_me);
  perform public.session_timetable_lock(p_workspace_id);
  select * into a from public.member_absences x where x.id = a.id for update;
  if a.state = 'approved' and a.starts_at > now() then
    update public.member_absences set state = 'withdrawn' where id = a.id;
  elsif a.state in ('approved', 'in_force') then
    perform public.refuse('DKO19', '{"reason": "begun"}'::jsonb, 'an absence that has begun is ended by returning');
  elsif a.state <> 'withdrawn' then
    perform public.refuse('DKO19', jsonb_build_object('reason', 'state', 'state', a.state), 'this absence is settled');
  end if;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$fn$;
revoke execute on function public.absence_withdraw_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.absence_withdraw_v1(uuid, uuid, uuid) to authenticated;

-- A longer absence. One in force without an end is looked at again on [p_until]. More days of an approved one, up to and with
-- [p_until], are asked for like the first ones: they are taken once whoever decides says yes.
create function public.absence_extend_v1(p_workspace_id uuid, p_request_id uuid, p_absence_id uuid, p_until date)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences := public.absence_of(p_workspace_id, v_me, p_absence_id);
  v_zone text;
  v_done jsonb;
  v_end timestamptz;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_extend',
    md5(concat_ws('|', v_me, p_absence_id, coalesce(p_until::text, '-'))));
  if v_done is not null then
    return v_done;
  end if;
  select w.timezone into v_zone from public.workspaces w where w.id = p_workspace_id;
  v_end := (p_until + 1)::timestamp at time zone v_zone;
  perform public.session_timetable_lock(p_workspace_id);
  select * into a from public.member_absences x where x.id = a.id for update;
  if a.state = 'in_force' then
    if p_until is null or p_until <= (now() at time zone v_zone)::date then
      perform public.refuse('DKO19', '{"reason": "earlier"}'::jsonb, 'the next look is on a day to come');
    end if;
    update public.member_absences set review_on = p_until where id = a.id;
  elsif a.state = 'approved' and a.ends_at > now() then
    if v_end is null or v_end <= a.ends_at then
      perform public.refuse('DKO19', '{"reason": "earlier"}'::jsonb, 'a longer absence ends later');
    end if;
    perform public.absence_ask(a, v_me, p_until, v_end);
  elsif a.state in ('approved', 'ended') then
    perform public.refuse('DKO19', '{"reason": "over"}'::jsonb, 'this absence is over');
  else
    perform public.refuse('DKO19', jsonb_build_object('reason', 'state', 'state', a.state), 'only an absence that stands is made longer');
  end if;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$fn$;
revoke execute on function public.absence_extend_v1(uuid, uuid, uuid, date) from public, anon;
grant execute on function public.absence_extend_v1(uuid, uuid, uuid, date) to authenticated;

-- The person is back: the absence ends now.
create function public.absence_return_v1(p_workspace_id uuid, p_request_id uuid, p_absence_id uuid)
returns jsonb language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences := public.absence_of(p_workspace_id, v_me, p_absence_id);
  v_done jsonb;
begin
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'absence_return', md5(concat_ws('|', v_me, p_absence_id)));
  if v_done is not null then
    return v_done;
  end if;
  perform public.absence_unask(a.id, v_me);
  perform public.session_timetable_lock(p_workspace_id);
  select * into a from public.member_absences x where x.id = a.id for update;
  if a.state in ('requested', 'withdrawn', 'declined') then
    perform public.refuse('DKO19', jsonb_build_object('reason', 'state', 'state', a.state), 'only an absence that stands is ended');
  elsif a.starts_at > now() then
    perform public.refuse('DKO19', '{"reason": "not_begun"}'::jsonb, 'an absence to come is withdrawn');
  elsif a.state = 'ended' or a.ends_at <= now() then
    perform public.refuse('DKO19', '{"reason": "over"}'::jsonb, 'this absence is over');
  end if;
  update public.member_absences x
     set state = 'ended', ends_at = now(), review_on = null,
         last_day = (select (now() at time zone w.timezone)::date from public.workspaces w where w.id = x.workspace_id)
   where x.id = a.id;
  return public.command_request_end(p_workspace_id, p_request_id, public.absence_answer(a.id));
end;
$fn$;
revoke execute on function public.absence_return_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.absence_return_v1(uuid, uuid, uuid) to authenticated;

-- ── the decision ────────────────────────────────────────────────────────────────────────────────────────────────────

-- What becomes of an absence when its request is decided: yes makes it approved up to the end that was asked; no, no answer
-- and a withdrawal leave an approved one as it was. A class given to the person while this yes waited for the timetable
-- was not known to whoever says it: the yes is refused, naming it, and can be said again.
create function public.member_absence_decided()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_ends timestamptz := (new.payload ->> 'ends_at')::timestamptz;
  v_known uuid[];
  v_new record;
  a public.member_absences;
begin
  if new.type <> 'member_absence' or old.status <> 'pending' or new.status = 'pending' then
    return new;
  end if;
  select * into a from public.member_absences x
   where x.workspace_id = new.workspace_id and x.id = (new.payload ->> 'absence_id')::uuid;
  if new.status = 'confirmed' then
    v_known := array(select l.session_id from public.absence_leads(a.workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l);
    perform public.session_timetable_lock(new.workspace_id);
    perform public.session_leaders_lock(array(select p.id from public.session_practitioners p
                                               where p.workspace_id = a.workspace_id and p.member_id = a.member_id));
    -- a statement of its own after the locks: it sees what the one waited for left
    select s.id, s.starts_at into v_new
      from public.absence_leads(a.workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l
      join public.sessions s on s.id = l.session_id
     where l.session_id <> all (v_known) order by s.starts_at limit 1;
    if v_new.id is not null then
      perform public.refuse('DKO02', jsonb_build_object('reason', 'class_assigned', 'session_id', v_new.id, 'starts_at', v_new.starts_at),
        'a class was given to this person meanwhile');
    end if;
  end if;
  select * into a from public.member_absences x where x.id = a.id for update;
  if new.status = 'confirmed' and a.state in ('requested', 'approved') then
    update public.member_absences
       set state = 'approved', ends_at = v_ends, last_day = (new.payload ->> 'last_day')::date
     where id = a.id;
  elsif a.state = 'requested' then
    update public.member_absences set state = case new.status when 'withdrawn' then 'withdrawn' else 'declined' end
     where id = a.id;
  end if;
  return new;
end;
$fn$;
revoke execute on function public.member_absence_decided() from public, anon, authenticated;
create trigger events_member_absence
  after update of status on public.events
  for each row execute function public.member_absence_decided();

-- ── the reads ───────────────────────────────────────────────────────────────────────────────────────────────────────

-- The kind of an absence, for the person it is about and for whoever may decide it by the policy as it stands. Everybody else
-- is answered as for an absence that does not exist.
create function public.absence_kind_v1(p_workspace_id uuid, p_absence_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  if a.id is null or (a.member_id <> v_me and not public.absence_decided_by(a, v_me)) then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  return jsonb_build_object('absence_id', a.id, 'kind', a.kind);
end;
$fn$;
revoke execute on function public.absence_kind_v1(uuid, uuid) from public, anon;
grant execute on function public.absence_kind_v1(uuid, uuid) to authenticated;

-- The absences between two days of the business that the caller reads (absence_reader). Who only plans gets the time and the
-- state 'away'. [asked_until] is the last day of more days asked for; [unanswered] says that nobody decided in time.
create function public.absences_v1(p_workspace_id uuid, p_from date, p_to date)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
begin
  return (
    select coalesce(jsonb_agg(jsonb_build_object('absence_id', r.id, 'member_id', r.member_id, 'practitioner_id', p.id,
             'person', coalesce(p.display_name, nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''),
             'starts_at', r.starts_at, 'ends_at', r.ends_at, 'mine', r.member_id = v_me)
             || case r.reader when 'whole' then jsonb_build_object('state', r.state, 'first_day', r.first_day,
                  'last_day', r.last_day, 'review_on', r.review_on, 'event_id', r.event_id,
                  'asked_until', case when e.status = 'pending' and r.state = 'approved' then e.payload -> 'last_day' end,
                  'unanswered', r.state = 'declined' and e.status = 'expired')
                else '{"state": "away"}'::jsonb end order by r.starts_at, r.id), '[]'::jsonb)
      from (select a.*, public.absence_reader(a, v_me) as reader from public.member_absences a
             where a.workspace_id = p_workspace_id and a.first_day <= p_to and coalesce(a.last_day, 'infinity'::date) >= p_from) r
      join public.members m on m.id = r.member_id
      left join public.session_practitioners p on p.workspace_id = r.workspace_id and p.member_id = r.member_id
      left join public.events e on e.id = r.event_id
     where r.reader is not null);
end;
$fn$;
revoke execute on function public.absences_v1(uuid, date, date) from public, anon;
grant execute on function public.absences_v1(uuid, date, date) to authenticated;

-- The classes, course dates and appointments an absence touches, for whoever reads the absence: each with what the person
-- does in it, whether another teacher who is not away remains, and how many booked; the people booked for whoever reads the
-- roster or plans. An open request, also one for more days, is answered as if it were granted. Nothing is changed.
create function public.absence_sessions_v1(p_workspace_id uuid, p_absence_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.absence_caller(p_workspace_id);
  v_people boolean := public.has_permission(p_workspace_id, 'viewRoster') or public.has_permission(p_workspace_id, 'manageServices');
  v_ends timestamptz;
  v_reader text;
  a public.member_absences;
begin
  select * into a from public.member_absences x where x.workspace_id = p_workspace_id and x.id = p_absence_id;
  v_reader := public.absence_reader(a, v_me);
  if a.id is null or v_reader is null then
    perform public.refuse('DKO19', '{"reason": "unknown"}'::jsonb, 'no such absence');
  end if;
  -- more days that are only asked for belong to the whole absence; the interval is the approved one
  v_ends := coalesce(case when v_reader = 'whole' then
                       (select (e.payload ->> 'ends_at')::timestamptz from public.events e
                         where e.id = a.event_id and e.status = 'pending') end, a.ends_at);
  return jsonb_build_object('absence_id', a.id, 'starts_at', a.starts_at, 'ends_at', v_ends, 'sessions', (
    select coalesce(jsonb_agg(jsonb_build_object('session_id', s.id,
             'what', case when s.origin = 'appointment' then 'appointment' when s.course_series_id is not null then 'course' else 'class' end,
             'service', v.name, 'starts_at', s.starts_at, 'ends_at', s.ends_at, 'practitioner_id', l.practitioner_id,
             'role', l.role, 'lead', l.position = 0,
             'other_teacher', exists (select 1 from public.session_leaders o
                                       where o.session_id = s.id and o.practitioner_id <> l.practitioner_id and o.role = 'teacher'
                                         and isempty(public.session_practitioner_away(s.workspace_id, o.practitioner_id,
                                                                                      tstzrange(s.starts_at, s.ends_at, '[)')))),
             'booked', b.count, 'people', case when v_people then b.people end) order by s.starts_at, s.id), '[]'::jsonb)
      from public.absence_leads(p_workspace_id, a.member_id, tstzrange(a.starts_at, v_ends, '[)')) l
      join public.sessions s on s.id = l.session_id
      join public.services v on v.id = s.service_id
      cross join lateral (
        select count(*) as count, coalesce(jsonb_agg(jsonb_build_object('booking_id', k.id, 'member_id', k.member_id, 'person',
                 coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')) order by k.id), '[]'::jsonb) as people
          from public.session_bookings k join public.members m on m.id = k.member_id
         where k.session_id = s.id and k.state in ('booked', 'held')) b
     where a.state in ('requested', 'approved', 'in_force')));
end;
$fn$;
revoke execute on function public.absence_sessions_v1(uuid, uuid) from public, anon;
grant execute on function public.absence_sessions_v1(uuid, uuid) to authenticated;

-- ── one date of the timetable ───────────────────────────────────────────────────────────────────────────────────────

-- Who leads the date [p_day] of a timetable entry, and when, with the exception [x] of that date (all null: none).
create function public.session_date_placed(e public.session_timetable_entries, x public.session_timetable_exceptions, p_day date)
returns table (practitioner_id uuid, span tstzrange) language sql stable security definer set search_path = public as $fn$
  select (l ->> 'practitioner_id')::uuid, tstzrange(w.instant, w.instant + make_interval(mins => e.duration_minutes), '[)')
    from public.workspaces b
    cross join lateral public.session_wall_instant(coalesce(x.moved_to_date, p_day), coalesce(x.moved_to_time, e.starts_local),
                                                   b.timezone, e.dst_policy) w
    cross join lateral jsonb_array_elements(public.session_leaders_led_by(
      coalesce(x.leaders, public.session_entry_leaders_list(e.id)), coalesce(x.practitioner_id, e.practitioner_id))) l
   where b.id = e.workspace_id
$fn$;
revoke execute on function public.session_date_placed(public.session_timetable_entries, public.session_timetable_exceptions, date)
  from public, anon, authenticated;

-- Refuses what was just written for the date [p_day] when it puts somebody onto a time they are away. [p_before] is the
-- exception it replaces: a person who led at that time before is not put there now, so other changes of the date pass.
create function public.session_date_present(e public.session_timetable_entries, p_before public.session_timetable_exceptions, p_day date)
returns void language plpgsql stable security definer set search_path = public as $fn$
declare
  x public.session_timetable_exceptions;
begin
  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_day;
  if exists (select 1 from (select * from public.session_date_placed(e, x, p_day)
                            except select * from public.session_date_placed(e, p_before, p_day)) n
              where not isempty(public.session_practitioner_away(e.workspace_id, n.practitioner_id, n.span))) then
    raise exception 'the practitioner is away then' using errcode = 'DKO02', detail = 'practitioner_away',
          hint = coalesce(x.moved_to_date, p_day)::text;
  end if;
end;
$fn$;
revoke execute on function public.session_date_present(public.session_timetable_entries, public.session_timetable_exceptions, date)
  from public, anon, authenticated;

-- Once the date is written, session_date_present judges who was put where; the other lines are as they were.
-- restates 1074: 4 of 96 lines change
create or replace function public.session_exception_save(p_workspace_id uuid, p_entry_id uuid, p_expected_revision integer, p_recurrence_date date, p_change jsonb, p_booked text DEFAULT 'keep'::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  e public.session_timetable_entries;
  v_kind text := p_change ->> 'kind';
  v_result jsonb;
  x public.session_timetable_exceptions;
  s public.sessions;
  v_lead uuid := (p_change ->> 'practitioner_id')::uuid;
  v_leaders jsonb;
  v_capacity int;
  v_booked int;
begin
  perform public.session_timetable_guard(p_workspace_id);
  perform public.session_timetable_lock(p_workspace_id);
  -- #3636 what becomes of the booked sessions the change touches: keep, move with it, or cancel (the people booked
  -- are told while the session notices are on)
  if coalesce(p_booked, 'keep') not in ('keep', 'move', 'cancel') then
    raise exception 'a booked session is kept, moved or cancelled' using errcode = 'DKO01', detail = 'booked_unknown';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('session_entry:' || p_entry_id::text, 0));
  select * into e from public.session_timetable_entries t where t.id = p_entry_id and t.workspace_id = p_workspace_id;
  if e.id is null then
    raise exception 'no such timetable entry' using errcode = 'DKO01', detail = 'entry_unknown';
  end if;
  if e.revision is distinct from p_expected_revision then
    raise exception 'the entry changed since it was read' using errcode = 'DKO05', detail = e.revision::text;
  end if;
  if extract(isodow from p_recurrence_date)::int <> e.weekday or p_recurrence_date < e.valid_from
     or (e.valid_until is not null and p_recurrence_date > e.valid_until) then
    raise exception 'the entry has no session that day' using errcode = 'DKO01', detail = 'not_a_recurrence';
  end if;
  if v_kind = 'moved' and exists (select 1 from public.closure_days c
                                   where c.workspace_id = p_workspace_id and c.day = (p_change ->> 'moved_to_date')::date) then
    raise exception 'the business is closed that day' using errcode = 'DKO01', detail = 'closed_day';
  end if;

  select * into x from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  if p_change is not null and v_kind is distinct from 'cancelled' then
    v_capacity := case when p_change ? 'capacity' then (p_change ->> 'capacity')::int else x.capacity end;
    if p_change ? 'leaders' then
      v_leaders := nullif(p_change -> 'leaders', 'null'::jsonb);
      if v_leaders is not null then
        v_leaders := public.session_leaders_given(p_workspace_id, e.service_id, v_leaders, p_change ->> 'practitioner_id');
      end if;
    elsif x.leaders is not null then
      v_leaders := public.session_leaders_led_by(x.leaders, coalesce(v_lead, x.practitioner_id));
    end if;
    v_lead := coalesce((v_leaders -> 0 ->> 'practitioner_id')::uuid, v_lead);
  end if;

  if p_change is null then
    delete from public.session_timetable_exceptions t where t.entry_id = e.id and t.recurrence_date = p_recurrence_date;
  else
    insert into public.session_timetable_exceptions (workspace_id, entry_id, recurrence_date, kind, moved_to_date,
                                                     moved_to_time, practitioner_id, room_id, leaders, capacity)
    values (p_workspace_id, e.id, p_recurrence_date, v_kind, (p_change ->> 'moved_to_date')::date,
            (p_change ->> 'moved_to_time')::time, v_lead, (p_change ->> 'room_id')::uuid,
            v_leaders, v_capacity)
    on conflict (workspace_id, entry_id, recurrence_date) do update
      set kind = excluded.kind, moved_to_date = excluded.moved_to_date, moved_to_time = excluded.moved_to_time,
          practitioner_id = excluded.practitioner_id, room_id = excluded.room_id,
          leaders = excluded.leaders, capacity = excluded.capacity;
  end if;
  -- nobody is put onto a time they are away; calling the date off is always possible
  if v_kind is distinct from 'cancelled' then
    perform public.session_date_present(e, x, p_recurrence_date);
  end if;
  -- The places of the date, never fewer than are taken. They change on a booked date too: everybody booked keeps their
  -- place, so there is nothing to keep, move or call off.
  if v_capacity is distinct from x.capacity and v_kind is distinct from 'cancelled' then
    perform public.session_entries_lock(array[e.id]);
    select * into s from public.sessions t
     where t.entry_id = e.id and t.recurrence_date = p_recurrence_date and t.occurrence_index = 0 and t.state = 'scheduled' for update;
    v_booked := public.session_places_taken(s.id);
    if coalesce(v_capacity, e.capacity) < v_booked then
      perform public.refuse('DKO01', jsonb_build_object('reason', 'places_booked', 'booked', v_booked), 'more places are booked that day');
    end if;
    update public.sessions set capacity = coalesce(v_capacity, e.capacity), revision = revision + 1
     where id = s.id and capacity <> coalesce(v_capacity, e.capacity);
  end if;
  update public.session_timetable_entries set revision = revision + 1 where id = e.id returning * into e;

  v_result := public.session_generate(e.id, public.session_horizon(p_workspace_id), coalesce(p_booked, 'keep'));
  -- more places than before go to the people waiting first
  if coalesce(v_capacity, e.capacity) > s.capacity then
    while public.session_promote_first(p_workspace_id, s.id) is not null loop
    end loop;
  end if;
  return jsonb_build_object('entry_id', e.id, 'revision', e.revision, 'sessions', v_result);
end;
$function$;
revoke execute on function public.session_exception_save(uuid, uuid, integer, date, jsonb, text) from public, anon;

-- ── a membership erased ─────────────────────────────────────────────────────────────────────────────────────────────

-- The absences of a person whose membership is erased: the open request is withdrawn, the rows and the answers kept for a
-- retry go. Nothing about them has to be kept.
create function public.member_absences_erase(p_workspace_id uuid, p_member uuid)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  perform public.absence_unask(a.id, p_member)
     from public.member_absences a where a.workspace_id = p_workspace_id and a.member_id = p_member;
  delete from public.member_absences where workspace_id = p_workspace_id and member_id = p_member;
  delete from public.command_request
   where workspace_id = p_workspace_id and outcome ->> 'member_id' = p_member::text
     and command in ('absence_request', 'absence_withdraw', 'absence_report', 'absence_extend', 'absence_return');
end;
$fn$;
revoke execute on function public.member_absences_erase(uuid, uuid) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- erase_my_membership: the absences go with the addresses
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.erase_my_membership(uuid)'::regprocedure),
    $o$  perform public.customer_addresses_erase(p_workspace_id, v_me.id);$o$,
    $n$  perform public.customer_addresses_erase(p_workspace_id, v_me.id);
  perform public.member_absences_erase(p_workspace_id, v_me.id);$n$);
  if v_def is null then
    raise exception '1341: erase_my_membership anchor is not found exactly once' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- What the person reads before: the absences are counted among what goes.
-- restates 0327: 2 of 81 lines change
create or replace function public.preview_my_erasure(p_workspace_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_me public.members;
  v_country text;
  v_last boolean;
begin
  v_me := public.my_active_member(p_workspace_id);
  select w.country_code into v_country from public.workspaces w where w.id = p_workspace_id;
  v_last := not exists (select 1 from public.members
                         where user_id = v_me.user_id and status = 'active'
                           and id <> v_me.id);
  return jsonb_build_object(
    'removed', jsonb_build_array(
      jsonb_build_object('store', 'messages_sent', 'count',
        (select count(*) from public.member_notes where from_member_id = v_me.id)),
      jsonb_build_object('store', 'custom_answers', 'count',
        (select count(*) from public.workspace_field_values v
          where v.member_id = v_me.id and v.held_until is null
            and not exists (select 1 from public.workspace_field_retention_holds h
                             where h.definition_id = v.definition_id))),
      jsonb_build_object('store', 'absences', 'count',
        (select count(*) from public.member_absences where member_id = v_me.id)),
      jsonb_build_object('store', 'profile', 'count', case when v_last then 1 else 0 end,
        'note', case when v_last then 'name, contact and identity details, address, birthday, photo, WhatsApp, status and VAT id are cleared'
                     else 'kept while you are a member of another space' end)),
    'restricted', jsonb_build_array(
      jsonb_build_object('store', 'open_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = v_me.id and status in ('reserved', 'checked_in')),
        'note', 'cancelled')),
    'retained', jsonb_build_array(
      jsonb_build_object('store', 'invoices', 'count',
        (select count(*) from public.invoices where member_id = v_me.id),
        'basis', 'accounting evidence the space must keep; issued documents are not rewritten',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'invoice') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'invoice') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'invoices') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'invoices')),
      jsonb_build_object('store', 'ledger_entries', 'count',
        (select count(*) from public.ledger_entries where member_id = v_me.id),
        'basis', 'the space''s accounts',
        'period', coalesce((public.retention_rule_for(p_workspace_id, 'books') ->> 'years') || ' years'
                           || case when public.retention_rule_for(p_workspace_id, 'books') ->> 'from' = 'fiscal_year_end'
                                   then ' from the end of the fiscal year' else ' from the document date' end
                           || ' (' || (case when public.retention_rule_for(p_workspace_id, 'books') ->> 'country' = '*' then 'default rule'
                                            else public.retention_rule_for(p_workspace_id, 'books') ->> 'country' end) || ')',
                           'the statutory accounting period of ' || coalesce(v_country, 'the workspace''s country')),
        'until', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries') ->> 'retain_until',
        'retention', public.retention_member_records(p_workspace_id, v_me.id, 'ledger_entries')),
      jsonb_build_object('store', 'past_reservations', 'count',
        (select count(*) from public.reservations
          where member_id = v_me.id and status not in ('reserved', 'checked_in')),
        'basis', 'the space''s occupancy record',
        'period', 'the workspace''s booking-history limit'),
      jsonb_build_object('store', 'membership_row', 'count', 1,
        'basis', 'links the retained records above; pseudonymous (a UUID), not anonymous',
        'period', 'the life of the space'),
      jsonb_build_object('store', 'custom_answers_under_hold', 'count',
        (select count(*) from public.workspace_field_values v
          join public.workspace_field_retention_holds h on h.definition_id = v.definition_id
          where v.member_id = v_me.id),
        'basis', 'a retention hold the owner documented for that question',
        'period', 'the hold''s own period, then deleted')),
    'pending_external', jsonb_build_array(
      jsonb_build_object('store', 'other_installations',
        'note', 'another DesKilo installation is a separate controller; ask it directly'),
      jsonb_build_object('store', 'device_caches',
        'note', 'cleared when you sign out of each device'),
      jsonb_build_object('store', 'operator_backups',
        'note', 'expire on the operator''s backup rotation'))
  );
end $function$;
revoke execute on function public.preview_my_erasure(uuid) from public, anon;

-- ── the feature ─────────────────────────────────────────────────────────────────────────────────────────────────────

-- BEGIN FEATURE REGISTRY ROWS (dart run tool/build_feature_registry_sql.dart)
insert into public.feature_registry_entries (feature_key, parent, default_on, core, countries) values
('memberAbsences', null, false, false, null)
on conflict (feature_key) do update set parent = excluded.parent, default_on = excluded.default_on, core = excluded.core, countries = excluded.countries;
-- END FEATURE REGISTRY ROWS

-- BEGIN TEMPLATE FIELD ROWS (dart run tool/build_template_field_registry_sql.dart)
insert into public.template_field_entries (field_id, entry) values
('workspace.feature_flags.memberAbsences', '{"entity":"features","type":"boolean","portability":"literal","absent":"registry_default","process":"workspaceAccess"}')
on conflict (field_id) do update set entry = excluded.entry;
-- END TEMPLATE FIELD ROWS

-- the builtin template association_fr names every feature (dart run tool/build_builtin_templates.dart)
insert into public.workspace_templates
  (key, name, description, sort_order, visibility, schema_version, template_version,
   tags, entities, configuration, floor_plan)
values (
  'association_fr',
  'Association de coworking (France)',
  'Pour une association de coworking en France : demi-journées de 7 h à 13 h et de 13 h à 19 h du lundi au vendredi, jours fériés de l''année et de la suivante, cotisations à 50 % et 100 %, deux carnets prépayés pour qui ne cotise pas, les rôles du bureau, un calendrier où se prennent les validations, les mots de l''association, et deux étages prêts à réserver.',
  1,
  'builtin',
  1,
  1,
  array['association', 'coworking', 'france'],
  array['identity', 'tariffs', 'credit_products', 'floor_plan', 'booking_rules', 'closure_days', 'lexicon', 'workspace_roles', 'features'],
  $cfg${"workspace":{"default_locale":"fr","vat_regime":"not_subject","booking_rules":{"granularity":"half_day","open_weekdays":[1,2,3,4,5],"work_start_minutes":420,"half_boundary_minutes":780,"work_end_minutes":1140,"max_series_days":180,"advance_horizon_days":90,"max_duration_minutes":1440,"min_duration_minutes":30},"subscription_levels":{"allow_custom":false,"extra_levels":[],"enabled_presets":[50,100]},"feature_flags":{"accessorySupplements":false,"accountingBook":false,"accountingConnectors":false,"accountingExportProfiles":false,"accountingPeriods":false,"adminInvoicing":false,"adminLevelAssign":false,"adminSeatBlocking":false,"assetRegister":false,"autoCheckInOut":false,"availabilitySearch":false,"badgeSignIn":false,"bankImport":false,"biReportDesigner":false,"billingCustomers":false,"bookForOthers":true,"bookingGate":true,"bookingPolicies":true,"businessesSummary":true,"calendarFileExport":true,"calendarHub":true,"calendarTab":true,"calendarValidations":true,"calendarViews":true,"capacityKpi":false,"captureProtection":true,"carnets":true,"clientRecords":false,"coOwner":false,"configurableSettings":false,"configurationTransfer":false,"counterCashReasons":false,"counterEmbeddedTerminal":false,"counterIscaFr":false,"counterOfflineCash":false,"counterReceiptPrinter":false,"counterReceipts":false,"counterStockOnKeys":false,"counterTagSales":false,"counterTillLayout":false,"counterTillSessions":false,"counterTseDe":false,"customFields":false,"customRoles":true,"customerQuotes":false,"dataAccessLog":false,"dataExport":true,"dataReport":true,"decisionSurface":false,"deletionRequests":true,"demoMode":false,"deployments":false,"documents":true,"dunning":false,"einvoiceCustomerDelivery":false,"environmentPairs":false,"eventsTab":false,"expenseCategories":false,"expenseRepartition":false,"expenseRepartitionWizard":false,"externalRooms":false,"financeFaces":true,"foreignCurrencyPurchases":false,"formHelpHints":true,"goodsDelivery":false,"guestParticipation":false,"guestPasses":false,"holidayImport":false,"inputVat":false,"instanceWizard":false,"invoiceAddressWindow":false,"invoiceCreditNotes":false,"invoiceEmail":false,"invoiceJourney":false,"invoicePdfTemplate":false,"invoiceSettlement":false,"invoicing":true,"invoicingWizard":false,"kioskEnrolment":false,"kioskMemberPhotos":false,"kioskMode":false,"letterStandard":false,"levelBooking":false,"mainActivitiesOrder":false,"managedProfileAccess":false,"managedProfiles":false,"mcpAccess":false,"meetingRooms":false,"memberAbsences":false,"memberAccountMenu":false,"memberDataExport":true,"memberEnvironments":false,"memberGettingStarted":true,"memberNotifications":true,"memberOrigin":false,"memberPage":false,"memberPaymentTerms":false,"memberReports":false,"membersDirectory":false,"messageForwarding":true,"messageGestures":true,"messageMentions":true,"messagesHub":true,"moneyTab":true,"mtdSubmission":false,"multiSite":false,"navigationStyle":true,"nfcBadges":false,"nfcSeatTags":false,"notificationGrouping":false,"numberSequences":false,"oneTimeCustomers":false,"onlinePayments":false,"organisation":true,"parking":false,"paymentReminders":false,"paymentTermProfiles":false,"pdfExport":true,"performanceTraces":false,"personalInfo":true,"personalShell":false,"placeBooking":true,"placeFeedback":true,"planDecor":true,"planMemberPhotos":false,"planObjectDelete":true,"premisesLease":false,"priceNegotiations":false,"privacyRecords":false,"promotions":false,"publicHolidays":false,"publicListings":false,"purchaseAnalytics":false,"purchaseOrders":false,"purchases":false,"pushNotifications":true,"qrBadges":false,"quickSearch":true,"recapitulativeStatement":false,"recordingPrivacy":false,"regionalFormats":true,"reminderEmail":false,"reportDesignExchange":false,"reportDesigner":false,"reportLayouts":false,"reportTexts":false,"richMessageRefs":true,"roleAssignment":true,"roleManagement":true,"salesOrders":false,"salesTax":false,"scheduledExpenses":false,"seatDayTimeline":true,"seriesBooking":true,"serviceCategories":false,"serviceFulfilment":false,"services":true,"sessionAppointments":false,"sessionFreelanceFees":false,"sessionNotices":false,"sessionPasses":false,"sessionRequests":false,"sessionRoomHire":false,"sessionRoomReservations":false,"sessions":false,"settlementFold":false,"setupGuide":true,"singleRoomLevelNames":true,"spaceInquiries":true,"spaceQrCodes":true,"spaceRental":false,"standaloneInvoicing":false,"stockCountReasons":false,"stockCounts":false,"stockCycleCounts":false,"stockExpiryReport":false,"stockHandlingUnits":false,"stockItemGroups":false,"stockLabels":false,"stockLots":false,"stockManagement":false,"stockReceiving":false,"stockReorder":false,"stockReturns":false,"stockScanning":false,"stockTagReads":false,"stockTags":false,"stockTakeOut":false,"subscriptionInvoices":false,"supplierContacts":false,"supplyClassification":false,"supplyExpenses":false,"taskRecorder":false,"tillCategories":false,"uiAnimations":true,"uniqueMonograms":true,"unitsOfMeasure":false,"usageInvoices":false,"usageRecords":false,"usageReport":false,"useCatalogue":false,"validationChain":false,"validationScopes":false,"vatCounterparty":false,"vatDeclarations":false,"vatFilingProfiles":false,"vatGroups":false,"vatManagement":false,"vatRateHistory":false,"vatReport":false,"viesVerification":false,"webMcp":false,"whatsappIntegration":false,"workingHours":true,"workspaceBranding":false,"workspaceLibrary":false,"workspaceOverview":false,"workspaceStatus":false,"workspaceVocabulary":true},"lexicon":{"fr":{"spaceKindSeat":"Place","spaceKindLevel":"Étage","shellReserveButton":"Réservations"}}},"tables":{"fee_bands":[{"from_pct":0,"to_pct":50,"fee_cents":5000,"overage_fee_cents":0},{"from_pct":50,"to_pct":100,"fee_cents":10000,"overage_fee_cents":0}],"workspace_roles":[{"key":"tresorier","names":{"fr":"Trésorier·ère","en":"Treasurer","de":"Kassenwart","es":"Tesorero/a","it":"Tesoriere"},"permissions":["viewFinances","issueInvoices","manageBilling","approveExpenses","exportData"],"sort_order":1,"active":true},{"key":"secretaire","names":{"fr":"Secrétaire","en":"Secretary","de":"Schriftführer","es":"Secretario/a","it":"Segretario"},"permissions":["manageMembers","manageDocuments","viewPersonalData"],"sort_order":2,"active":true},{"key":"referent_salle","names":{"fr":"Référent·e de salle","en":"Room steward","de":"Raumverantwortlicher","es":"Responsable de sala","it":"Referente di sala"},"permissions":["manageReservations","manageValidation","operateKiosk"],"sort_order":3,"active":true}],"credit_products":[{"name":"Carnet 10 demi-journées","half_days":10,"price_cents":5000,"validity_months":null,"active":true,"sort_order":1},{"name":"Carnet 20 demi-journées","half_days":20,"price_cents":8000,"validity_months":null,"active":true,"sort_order":2}]},"holidays":{"years":2}}$cfg$::jsonb,
  $tpl$[{"name":"Rez-de-chaussée","sort_order":0,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle principale","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 1","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"A1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"A2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 2","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"B1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"B2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]},{"name":"Étage","sort_order":1,"bookable_as_whole":false,"price_cents":0,"background_path":"","site":null,"images":[],"offices":[{"name":"Salle du haut","color":0,"bookable_as_whole":true,"price_cents":0,"x":0,"y":0,"w":40,"h":24,"desks":[{"name":"Table 3","x":2,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"C1","x":4,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"C2","x":12,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]},{"name":"Table 4","x":22,"y":2,"w":14,"h":8,"bookable_as_whole":true,"price_cents":0,"seats":[{"name":"D1","x":24,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]},{"name":"D2","x":32,"y":4,"orientation":"n","chair":"standard","amenities":[],"accessories":[]}]}]}]}]$tpl$::jsonb
)
on conflict (key) where owner_workspace_id is null do update
  set name = excluded.name,
      description = excluded.description,
      sort_order = excluded.sort_order,
      schema_version = excluded.schema_version,
      template_version = public.workspace_templates.template_version + 1,
      tags = excluded.tags,
      entities = excluded.entities,
      configuration = excluded.configuration,
      floor_plan = excluded.floor_plan;

-- the level community/organised lists memberAbsences (dart run tool/build_setup_steps.dart)
-- restates 1327
create or replace function public.setup_level_catalogue()
returns jsonb language sql immutable set search_path = public as $fn$
  select $json${"processes":[{"process":"bookings","levels":[{"level":"none","features":[],"needs":[]},{"level":"simple","features":["seriesBooking","bookForOthers","spaceQrCodes","workingHours","planObjectDelete","bookingPolicies","seatDayTimeline","bookingGate","singleRoomLevelNames","calendarFileExport","placeFeedback","planDecor","placeBooking"],"needs":[]},{"level":"resources","features":["adminSeatBlocking","levelBooking","adminLevelAssign","planMemberPhotos","publicHolidays","holidayImport","guestParticipation","meetingRooms","parking","externalRooms","spaceRental"],"needs":[]},{"level":"measured","features":["kioskMode","nfcBadges","autoCheckInOut","nfcSeatTags","qrBadges","kioskMemberPhotos","badgeSignIn","capacityKpi","kioskEnrolment"],"needs":[]}]},{"process":"community","levels":[{"level":"basic","features":["calendarTab","eventsTab","pushNotifications","membersDirectory","memberNotifications","deletionRequests","roleManagement","notificationGrouping","calendarHub","richMessageRefs","personalInfo","messageGestures","calendarViews","messagesHub","memberPage","messageForwarding","captureProtection","roleAssignment","messageMentions"],"needs":[]},{"level":"organised","features":["whatsappIntegration","coOwner","validationScopes","validationChain","calendarValidations","managedProfiles","managedProfileAccess","memberOrigin","customRoles","customFields","clientRecords","memberAbsences"],"needs":[]}]},{"process":"money","levels":[{"level":"none","features":[],"needs":[]},{"level":"statements","features":["moneyTab","services","accessorySupplements","memberReports","dataAccessLog","financeFaces","priceNegotiations","serviceCategories","promotions"],"needs":[]},{"level":"invoices","features":["invoicing","adminInvoicing","invoicePdfTemplate","invoiceAddressWindow","dunning","paymentReminders","usageRecords","reportDesignExchange","reportLayouts","numberSequences","workspaceStatus","memberPaymentTerms","reportTexts","usageReport","letterStandard","subscriptionInvoices","usageInvoices","invoiceSettlement","invoiceJourney","reportDesigner","invoicingWizard","settlementFold","carnets","guestPasses","reminderEmail","invoiceEmail","standaloneInvoicing","billingCustomers","customerQuotes","serviceFulfilment","paymentTermProfiles","invoiceCreditNotes","sessions","sessionPasses","salesOrders","useCatalogue","sessionNotices","sessionAppointments","oneTimeCustomers","sessionRequests","sessionRoomReservations","sessionRoomHire"],"needs":[]}]},{"process":"payments","levels":[{"level":"off","features":[],"needs":[]},{"level":"online","features":["onlinePayments"],"needs":[{"process":"money","level":"statements"}]}]},{"process":"tax","levels":[{"level":"none","features":[],"needs":[]},{"level":"vat","features":["vatManagement","vatDeclarations","vatGroups","vatRateHistory","vatCounterparty","vatReport","supplyClassification","viesVerification","recapitulativeStatement","inputVat","salesTax","vatFilingProfiles"],"needs":[{"process":"money","level":"invoices"}]},{"level":"books","features":["einvoiceCustomerDelivery","accountingBook","accountingPeriods","accountingConnectors","bankImport","mtdSubmission","accountingExportProfiles"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"purchases","levels":[{"level":"none","features":[],"needs":[]},{"level":"expenses","features":["supplyExpenses","expenseRepartitionWizard","scheduledExpenses","expenseRepartition","expenseCategories","supplierContacts"],"needs":[{"process":"money","level":"invoices"}]},{"level":"full","features":["purchases","premisesLease","assetRegister","purchaseAnalytics","foreignCurrencyPurchases","purchaseOrders","stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","counterReceipts","counterTillSessions","stockTagReads","stockExpiryReport","stockHandlingUnits","counterOfflineCash","unitsOfMeasure","counterTillLayout","counterReceiptPrinter","counterEmbeddedTerminal","counterCashReasons","stockLabels","counterStockOnKeys","tillCategories","stockCountReasons","counterTagSales","goodsDelivery","counterTseDe","counterIscaFr","sessionFreelanceFees"],"needs":[{"process":"money","level":"invoices"}]}]},{"process":"presentation","levels":[{"level":"basic","features":["uniqueMonograms"],"needs":[]},{"level":"branded","features":["workspaceVocabulary","workspaceBranding"],"needs":[]},{"level":"public","features":["publicListings","spaceInquiries"],"needs":[]}]},{"process":"operations","levels":[{"level":"basic","features":["pdfExport","dataExport","documents","formHelpHints","uiAnimations","regionalFormats","memberDataExport","navigationStyle","demoMode","memberAccountMenu","memberGettingStarted","setupGuide","dataReport","quickSearch","organisation","privacyRecords","businessesSummary"],"needs":[]},{"level":"insight","features":["decisionSurface","biReportDesigner","workspaceOverview","mainActivitiesOrder"],"needs":[]},{"level":"advanced","features":["multiSite","environmentPairs","deployments","configurationTransfer","instanceWizard","memberEnvironments","workspaceLibrary","configurableSettings","performanceTraces"],"needs":[]}]},{"process":"assistant","levels":[{"level":"off","features":[],"needs":[]},{"level":"on","features":["recordingPrivacy","mcpAccess","taskRecorder","webMcp"],"needs":[]}]}],"catalogue_version":2,"additions":[{"addition":"door_tablet","process":"bookings","needs":"simple","or_feature":"sessions","features":["kioskMode","nfcBadges","qrBadges","kioskMemberPhotos","badgeSignIn","kioskEnrolment"]},{"addition":"payment_reminders","process":"money","needs":"invoices","features":["dunning","paymentReminders","reminderEmail"]},{"addition":"carnets","process":"money","needs":"invoices","features":["carnets"]},{"addition":"guest_passes","process":"money","needs":"invoices","features":["guestPasses"]},{"addition":"report_design","process":"money","needs":"invoices","features":["reportDesignExchange","reportLayouts","reportTexts","letterStandard","reportDesigner"]},{"addition":"stock","process":"purchases","needs":"expenses","features":["stockManagement","stockLots","stockReceiving","stockTakeOut","stockReorder","stockReturns","stockCounts","stockCycleCounts","stockItemGroups","stockTags","stockScanning","stockTagReads","stockExpiryReport","stockHandlingUnits","stockLabels","stockCountReasons","goodsDelivery"]}],"presets":[{"preset":"essentiel","levels":[{"process":"bookings","level":"simple"},{"process":"community","level":"basic"},{"process":"money","level":"statements"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"none"},{"process":"presentation","level":"basic"},{"process":"operations","level":"basic"},{"process":"assistant","level":"off"}],"additions":[]},{"preset":"standard","levels":[{"process":"bookings","level":"resources"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"off"},{"process":"tax","level":"none"},{"process":"purchases","level":"expenses"},{"process":"presentation","level":"branded"},{"process":"operations","level":"insight"},{"process":"assistant","level":"off"}],"additions":["payment_reminders","carnets","guest_passes","report_design"]},{"preset":"complet","levels":[{"process":"bookings","level":"measured"},{"process":"community","level":"organised"},{"process":"money","level":"invoices"},{"process":"payments","level":"online"},{"process":"tax","level":"books"},{"process":"purchases","level":"full"},{"process":"presentation","level":"public"},{"process":"operations","level":"advanced"},{"process":"assistant","level":"off"}],"additions":["door_tablet","payment_reminders","carnets","guest_passes","report_design","stock"]}]}$json$::jsonb;
$fn$;
revoke execute on function public.setup_level_catalogue() from public, anon, authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1341);
