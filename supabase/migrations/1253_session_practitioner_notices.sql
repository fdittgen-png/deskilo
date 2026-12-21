-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (three notice kinds and their event types; session_notices.booking_id may be empty for a notice about a whole session;
--  the booking trigger restated and one trigger on sessions; the notice judge and the choices restated; the dispatcher
--  patched at one anchor; an app of the last release reads the three types as unknown entries and skips the three
--  choices it does not know)
--
-- #3639 (studio S10, the practitioner's notices) -- whoever teaches a session is told, in their account and by push,
-- through the same outbox as the people who book:
--   * `session_booked_late`: somebody took a place after the session's cancellation deadline (the deadline of the
--     rules the booking was made under: inside it a booking can no longer be cancelled for free, so the class is
--     settled from then on). A place from the waiting list counts: it is a new person at short notice all the same.
--   * `session_cancelled_late`: somebody cancelled their own place after that deadline (cancelled_late, which only the
--     person's own cancellation sets: a business that cancels has decided it and is not told back).
--   * `session_below_minimum`: the session was called off at its check time because fewer people booked than its
--     smallest number (the job of 1078). It names no booking: the notice is about the whole session, once per revision.
-- The recipient is the member linked to the session's practitioner, not retired, while the notices are on; a
-- practitioner is never told what they did themselves. Just before the send the job judges the notice again: the
-- practitioner must still be the session's (a substitute takes the class, the earlier one is not told), the booking
-- still booked for a late booking, the session not started, and the practitioner's own choice. Each of the three is a
-- choice offered only to someone who teaches; no row is yes. Nothing here changes a booking or a session.

-- ── 1. the kinds ────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (as session_notices since 1078)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum')),
  alter column booking_id drop not null;
-- only the notice about a whole session names no booking
alter table public.session_notices drop constraint if exists session_notices_booking_named;
alter table public.session_notices add constraint session_notices_booking_named
  check (booking_id is not null or kind = 'session_below_minimum');
-- a notice about a whole session is one per session, recipient, kind and occasion
create unique index if not exists session_notices_session_once
  on public.session_notices (workspace_id, session_id, member_id, kind, occasion) where booking_id is null;

alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries
  add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum'));

alter table public.session_notice_choices drop constraint if exists session_notice_choices_kind_check;
alter table public.session_notice_choices
  add constraint session_notice_choices_kind_check
    check (kind in ('session_booked', 'session_reminder', 'session_booked_late', 'session_cancelled_late',
                    'session_below_minimum'));

-- ── 2. their event types ────────────────────────────────────────────────────────────────────────────────────────────
do $types$
declare
  r record;
  v_def text;
  v_type text;
begin
  for r in select * from (values
    ('events', 'events_type_check', 'type'),
    ('validation_policies', 'validation_policies_event_type_check', 'event_type')
  ) as c(table_name, constraint_name, column_name) loop
    foreach v_type in array array['session_booked_late', 'session_cancelled_late', 'session_below_minimum'] loop
      select pg_get_constraintdef(oid) into v_def from pg_constraint
       where conrelid = ('public.' || r.table_name)::regclass and conname = r.constraint_name;
      if v_def is null or position('CHECK (' in v_def) <> 1 then
        raise exception 'the event type constraint % is not there', r.constraint_name using errcode = 'P0001';
      end if;
      if position(quote_literal(v_type) in v_def) = 0 then
        execute format('alter table public.%I drop constraint %I', r.table_name, r.constraint_name);
        execute format('alter table public.%I add constraint %I ', r.table_name, r.constraint_name)
          || replace(v_def, 'CHECK (', format('CHECK (%I = %L OR ', r.column_name, v_type));
      end if;
    end loop;
  end loop;
end
$types$;

-- told, never decided; nobody reads them but the practitioner told
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_below_minimum', false, '{}'),
('session_booked_late', false, '{}'),
('session_cancelled_late', false, '{}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                 'session_booked_late', 'session_cancelled_late', 'session_below_minimum');

-- ── 3. what is told to whoever teaches ──────────────────────────────────────────────────────────────────────────────
-- Enqueues [p_kind] about session [p_s] (and booking [p_booking_id], or none for the whole session) for the member who
-- teaches it: once per occasion, in the caller's transaction, while the notices are on. Nobody is told when the
-- practitioner has no linked active member, and a practitioner is never told what they did themselves.
create or replace function public.session_practitioner_notice(p_s public.sessions, p_booking_id uuid, p_kind text,
                                                              p_occasion text)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, booking_id, session_id, member_id, occasion, revision, due_at)
  select p_s.workspace_id, p_kind, p_booking_id, p_s.id, p.member_id, p_occasion, p_s.revision, now()
    from public.session_practitioners p
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   where p.workspace_id = p_s.workspace_id and p.id = p_s.practitioner_id and p.retired_at is null
     and m.status = 'active' and m.user_id is distinct from auth.uid()
     and public.feature_effective(p_s.workspace_id, 'sessionNotices')
  on conflict do nothing
$fn$;
revoke execute on function public.session_practitioner_notice(public.sessions, uuid, text, text) from public, anon, authenticated;

-- A booking that becomes booked is told it is booked and queues its reminder; taken after the cancellation deadline,
-- whoever teaches is told too. A person's own cancellation after the deadline is told to whoever teaches. All in the
-- booking's own transaction.
-- restates 1166
create or replace function public.session_bookings_notices()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.sessions;
begin
  if not public.feature_effective(new.workspace_id, 'sessionNotices') then
    return null;
  end if;
  if new.state = 'booked' and (tg_op = 'INSERT' or old.state is distinct from 'booked') then
    perform public.session_notice(new, 'session_booked', 'booked');
    perform public.session_reminder_enqueue(new);
    if new.cancel_deadline is not null and now() > new.cancel_deadline then
      select * into v_s from public.sessions s where s.workspace_id = new.workspace_id and s.id = new.session_id;
      perform public.session_practitioner_notice(v_s, new.id, 'session_booked_late', 'booked_late');
    end if;
  elsif tg_op = 'UPDATE' and new.state = 'cancelled' and old.state is distinct from 'cancelled'
        and coalesce(new.cancelled_late, false) then
    select * into v_s from public.sessions s where s.workspace_id = new.workspace_id and s.id = new.session_id;
    perform public.session_practitioner_notice(v_s, new.id, 'session_cancelled_late', 'cancelled_late');
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_bookings_notices() from public, anon, authenticated;

-- A session called off below its smallest number is told to whoever teaches it, once for that revision.
create or replace function public.sessions_notices()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.state = 'cancelled' and old.state is distinct from 'cancelled' and new.state_reason = 'below_minimum' then
    perform public.session_practitioner_notice(new, null, 'session_below_minimum', 'r' || new.revision);
  end if;
  return null;
end;
$fn$;
revoke execute on function public.sessions_notices() from public, anon, authenticated;
drop trigger if exists sessions_notices on public.sessions;
create trigger sessions_notices after update of state on public.sessions
  for each row execute function public.sessions_notices();

-- ── 4. judged again, then sent ──────────────────────────────────────────────────────────────────────────────────────
-- Why [p_n] must not be sent now, or null to send it: read just before the send, from the state as it is. A booking
-- called off for its person (the session off, or the session going on without them) is told; a move is told while the
-- session still stands as that revision. A practitioner's notice goes only to whoever still teaches the session.
-- restates 1167
create or replace function public.session_notice_drop_reason(p_n public.session_notices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_m public.members;
  v_s public.sessions;
  v_b public.session_bookings;
begin
  if not public.feature_effective(p_n.workspace_id, 'sessionNotices') then
    return 'feature_off';
  end if;
  select * into v_m from public.members m where m.workspace_id = p_n.workspace_id and m.id = p_n.member_id;
  if v_m.id is null or v_m.status <> 'active' or v_m.user_id is null then
    return 'no_recipient';
  end if;
  select * into v_s from public.sessions s where s.workspace_id = p_n.workspace_id and s.id = p_n.session_id;
  select * into v_b from public.session_bookings b where b.workspace_id = p_n.workspace_id and b.id = p_n.booking_id;
  if p_n.kind in ('session_booked_late', 'session_cancelled_late', 'session_below_minimum')
     and not exists (select 1 from public.session_practitioners p
                      where p.workspace_id = p_n.workspace_id and p.id = v_s.practitioner_id
                        and p.member_id = p_n.member_id and p.retired_at is null) then
    return 'no_recipient';
  end if;
  if p_n.kind = 'session_called_off' then
    if v_s.state <> 'cancelled' and v_b.state <> 'cancelled' then return 'superseded'; end if;
  elsif p_n.kind = 'session_moved' then
    if v_b.state = 'cancelled' or v_s.state <> 'scheduled' or p_n.occasion <> 'r' || v_s.revision then
      return 'superseded';
    end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_place_offered' then
    if v_b.state <> 'offered' or v_b.offered_until <= now() or v_s.state <> 'scheduled' then return 'superseded'; end if;
  elsif p_n.kind in ('session_booked', 'session_booked_late') then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_cancelled_late' then
    if v_s.state <> 'scheduled' then return 'superseded'; end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  elsif p_n.kind = 'session_below_minimum' then
    if v_s.state <> 'cancelled' or v_s.state_reason is distinct from 'below_minimum' then return 'superseded'; end if;
  elsif p_n.kind = 'session_reminder' then
    if v_b.state <> 'booked' or v_s.state <> 'scheduled' or p_n.occasion <> public.session_reminder_occasion(v_s) then
      return 'superseded';
    end if;
    if v_s.starts_at <= now() then return 'lapsed'; end if;
  end if;
  if p_n.kind in ('session_booked', 'session_reminder', 'session_booked_late', 'session_cancelled_late',
                  'session_below_minimum')
     and exists (select 1 from public.session_notice_choices c
                  where c.workspace_id = p_n.workspace_id and c.member_id = p_n.member_id and c.kind = p_n.kind
                    and not c.enabled) then
    return 'declined';
  end if;
  return null;
end;
$fn$;
revoke execute on function public.session_notice_drop_reason(public.session_notices) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text
language plpgsql
as $f$
begin
  if position(p_old in p_def) = 0 then
    return null;
  end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- the dispatcher's one account entry per notice names the same kinds as the index above
do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(pg_get_functiondef('public.session_notices_dispatch(int)'::regprocedure),
    $o$'session_called_off', 'session_moved')$o$,
    $n$'session_called_off', 'session_moved',
                     'session_booked_late', 'session_cancelled_late', 'session_below_minimum')$n$);
  if v_def is null then
    raise exception 'session_notices_dispatch is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── 5. what a person chooses ────────────────────────────────────────────────────────────────────────────────────────
-- Each optional kind and whether the caller gets it: [{kind, enabled}]. The kinds about the sessions one teaches are
-- offered only to a member linked to a practitioner who is not retired.
-- restates 1166
create or replace function public.session_notice_choices_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_member uuid := public.session_notice_chooser(p_workspace_id);
  v_teaches boolean := exists (select 1 from public.session_practitioners p
                                where p.workspace_id = p_workspace_id and p.member_id = v_member and p.retired_at is null);
begin
  return (select jsonb_agg(jsonb_build_object('kind', k.kind, 'enabled', coalesce(c.enabled, true)) order by k.ord)
            from (values ('session_booked', 1, false), ('session_reminder', 2, false),
                         ('session_booked_late', 3, true), ('session_cancelled_late', 4, true),
                         ('session_below_minimum', 5, true)) k(kind, ord, teaching)
            left join public.session_notice_choices c
              on c.workspace_id = p_workspace_id and c.member_id = v_member and c.kind = k.kind
           where not k.teaching or v_teaches);
end;
$fn$;
revoke execute on function public.session_notice_choices_v1(uuid) from public, anon;
grant execute on function public.session_notice_choices_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1253);
