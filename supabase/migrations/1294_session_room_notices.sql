-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two notice kinds and their event types; session_notices gains the reservation such a notice speaks about and may name no
--  session for them too; four new functions; the judge and the two commands patched at one anchor each, the dispatcher at
--  two; the late charge and the price's read restated, the read answering one more key; an app of the last release reads
--  the types as an unknown entry)
--
-- A practitioner is told, in their account and by push, through the outbox of the session notices, of every room the
-- business reserves or moves for them:
--   * `session_room_reserved`: somebody else than the practitioner reserved a room for them;
--   * `session_room_moved`: somebody else than the practitioner gave their reservation another time or another room.
-- What practitioners do for themselves, an assistant acting for them included, tells nobody. The notice names the room and
-- the time and no price: whoever manages the services reads the outbox, and the price is for the practitioner and for
-- finance alone. It leads to the reservation, where its reader is shown the price under their own right.
-- Just before the send it is judged again: a reservation cancelled, moved again or no longer theirs is not told as it was.
-- A person does not choose these two: what they may owe is always told.
-- The price of a reservation, read by its practitioner or by finance, also says what cancelling it now would cost its
-- reader, by the same judge the cancelling itself asks.

-- ── 1. the kinds ────────────────────────────────────────────────────────────────────────────────────────────────────
-- audience: the person told, and whoever manages the services (the outbox's own readers)
alter table public.session_notices drop constraint if exists session_notices_kind_check;
alter table public.session_notices
  add constraint session_notices_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved')),
  -- the reservation a notice about a room speaks about; a notice goes with the reservation it names
  add column if not exists room_reservation_id uuid;
alter table public.session_notices drop constraint if exists session_notices_room_reservation_fk;
alter table public.session_notices add constraint session_notices_room_reservation_fk
  foreign key (workspace_id, room_reservation_id) references public.session_room_reservations (workspace_id, id) on delete cascade;
-- a notice about a pass or a room names no session, and always the pass or the reservation
alter table public.session_notices drop constraint if exists session_notices_session_named;
alter table public.session_notices add constraint session_notices_session_named
  check ((kind in ('session_pass_ending', 'session_room_reserved', 'session_room_moved')) = (session_id is null)
         and (kind = 'session_pass_ending') = (entitlement_id is not null)
         and (kind in ('session_room_reserved', 'session_room_moved')) = (room_reservation_id is not null));
alter table public.session_notices drop constraint if exists session_notices_booking_named;
alter table public.session_notices add constraint session_notices_booking_named
  check (booking_id is not null
         or kind in ('session_below_minimum', 'session_pass_ending', 'session_request_declined', 'session_room_reserved',
                     'session_room_moved'));
-- the notices of one reservation are numbered in the order they were written
create unique index if not exists session_notices_room_reservation_once
  on public.session_notices (workspace_id, room_reservation_id, occasion) where room_reservation_id is not null;
-- the stamp trigger rebuilds a row from its compiled form; recompile it now that session_notices has a new column
alter function public.system_columns_stamp() cost 100;

alter table public.session_notice_deliveries drop constraint if exists session_notice_deliveries_kind_check;
alter table public.session_notice_deliveries
  add constraint session_notice_deliveries_kind_check
    check (kind in ('session_place_offered', 'session_called_off', 'session_booked', 'session_reminder', 'session_moved',
                    'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                    'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved'));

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
    foreach v_type in array array['session_room_reserved', 'session_room_moved'] loop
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

-- told, never decided; nobody reads them but the person told
-- BEGIN EVENT TYPE ROWS (one row per event type; a new type is one more row)
insert into public.event_type_entries (event_type, waits_for_decision, view_permissions) values
('session_room_reserved', false, '{}'),
('session_room_moved', false, '{}')
on conflict (event_type) do update
  set waits_for_decision = excluded.waits_for_decision, view_permissions = excluded.view_permissions;
-- END EVENT TYPE ROWS

-- one account entry per notice, whatever its kind
drop index if exists public.events_session_notice_once;
create unique index events_session_notice_once on public.events ((payload ->> 'notice_id'))
  where type in ('session_booked', 'session_reminder', 'session_place_offered', 'session_called_off', 'session_moved',
                 'session_booked_late', 'session_cancelled_late', 'session_below_minimum', 'session_pass_ending',
                 'session_request_accepted', 'session_request_declined', 'session_room_reserved', 'session_room_moved');

-- ── 3. queued, judged, told ─────────────────────────────────────────────────────────────────────────────────────────
-- Queues the notice [p_kind] of the reservation [p_reservation_id] as it now stands for the member it is held for, while
-- the notices are on: never for the member [p_me] who acted, never for a room blocked for nobody, nor for a practitioner
-- without an account. The command holds the reservation, so its notices are numbered one after the other.
create or replace function public.session_room_notice(p_reservation_id uuid, p_kind text, p_me uuid)
returns void language sql volatile security definer set search_path = public as $fn$
  insert into public.session_notices (workspace_id, kind, room_reservation_id, member_id, occasion, revision, due_at, facts)
  select r.workspace_id, p_kind, r.id, m.id, k.number::text, k.number, now(),
         jsonb_build_object('room_id', r.room_id, 'starts_at', r.starts_at, 'ends_at', r.ends_at)
    from public.session_room_reservations r
    join public.session_practitioners p on p.workspace_id = r.workspace_id and p.id = r.practitioner_id
    join public.members m on m.workspace_id = p.workspace_id and m.id = p.member_id
   cross join lateral (select count(*)::int + 1 as number from public.session_notices n
                        where n.workspace_id = r.workspace_id and n.room_reservation_id = r.id) k
   where r.id = p_reservation_id and m.id is distinct from p_me and m.status = 'active' and m.user_id is not null
     and public.feature_effective(r.workspace_id, 'sessionNotices')
$fn$;
revoke execute on function public.session_room_notice(uuid, text, uuid) from public, anon, authenticated;

-- Why the notice [p_n] about a room must not be sent now, or null to send it: the reservation cancelled, moved since (by
-- anyone) or told by a later notice is superseded; one held for somebody else by now has no recipient; one over lapsed.
-- One that has begun is still told: the business may reserve a room for the hour under way.
create or replace function public.session_room_notice_drop_reason(p_n public.session_notices)
returns text language plpgsql stable security definer set search_path = public as $fn$
declare
  v_r public.session_room_reservations;
begin
  select * into v_r from public.session_room_reservations r
   where r.workspace_id = p_n.workspace_id and r.id = p_n.room_reservation_id;
  if v_r.id is null or v_r.state = 'cancelled'
     or (v_r.room_id, v_r.starts_at, v_r.ends_at) is distinct from
        ((p_n.facts ->> 'room_id')::uuid, (p_n.facts ->> 'starts_at')::timestamptz, (p_n.facts ->> 'ends_at')::timestamptz)
     or exists (select 1 from public.session_notices n
                 where n.workspace_id = p_n.workspace_id and n.room_reservation_id = p_n.room_reservation_id
                   and n.revision > p_n.revision) then
    return 'superseded';
  end if;
  if not exists (select 1 from public.session_practitioners p
                  where p.workspace_id = v_r.workspace_id and p.id = v_r.practitioner_id and p.member_id = p_n.member_id) then
    return 'no_recipient';
  end if;
  return case when v_r.ends_at <= now() then 'lapsed' end;
end;
$fn$;
revoke execute on function public.session_room_notice_drop_reason(public.session_notices) from public, anon, authenticated;

-- What the account entry of the notice [p_n] about a room says beside its kind: the reservation it leads to, the room as it
-- is called now, and the time. Nothing for a notice about anything else, and never a price.
create or replace function public.session_room_notice_entry(p_n public.session_notices)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce((select jsonb_build_object('room_reservation_id', p_n.room_reservation_id, 'room', r.name,
                                             'starts_at', p_n.facts -> 'starts_at', 'ends_at', p_n.facts -> 'ends_at')
                     from public.session_rooms r
                    where p_n.room_reservation_id is not null and r.workspace_id = p_n.workspace_id
                      and r.id = (p_n.facts ->> 'room_id')::uuid), '{}'::jsonb)
$fn$;
revoke execute on function public.session_room_notice_entry(public.session_notices) from public, anon, authenticated;

-- Why the notice [p_n] is not sent, or null: said once more just before it goes. A notice about a room is judged by its own
-- judge, once its recipient is known to be there; every other kind is judged as before.
-- restates 1254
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
  if p_n.kind = 'session_pass_ending' then
    return public.session_pass_ending_drop_reason(p_n);
  end if;
  if p_n.room_reservation_id is not null then
    return public.session_room_notice_drop_reason(p_n);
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
  elsif p_n.kind = 'session_booked'
        and exists (select 1 from public.session_join_requests r
                     where r.workspace_id = p_n.workspace_id and r.state = 'accepted'
                       and (r.booking_id = v_b.id or (r.enrolment_id is not null and r.enrolment_id = v_b.enrolment_id))) then
    return 'superseded';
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

do $patch$
declare
  v_def text;
begin
  -- the dispatcher says which room an entry is about, and keeps one account entry per notice for the new kinds too
  v_def := pg_get_functiondef('public.session_notices_dispatch(int)'::regprocedure);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'session_request_declined') then v_n.facts end)),$o$,
    $n$'session_request_declined') then v_n.facts end)
              || public.session_room_notice_entry(v_n)),$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$'session_request_accepted', 'session_request_declined')
      do nothing$o$,
    $n$'session_request_accepted', 'session_request_declined', 'session_room_reserved',
                     'session_room_moved')
      do nothing$n$);
  if v_def is null then
    raise exception 'session_notices_dispatch is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;

  -- the reservation and the move tell its practitioner, in the same transaction: what is taken back tells nobody
  v_def := pg_temp.anchor_replace(pg_get_functiondef(
      'public.session_room_reserve_core(uuid, uuid, uuid, text, timestamptz, timestamptz, uuid, text, int, int)'::regprocedure),
    $o$  perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
$o$,
    $n$  perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
  perform public.session_room_notice(v_r.id, 'session_room_reserved', v_me);
$n$);
  if v_def is null then
    raise exception 'session_room_reserve_core is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
  v_def := pg_temp.anchor_replace(pg_get_functiondef(
      'public.move_session_room_reservation_v1(uuid, uuid, uuid, timestamptz, timestamptz, uuid, int, int)'::regprocedure),
    $o$    perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
$o$,
    $n$    perform public.session_room_hire_freeze(p_workspace_id, v_r.id, v_hire);
    perform public.session_room_notice(v_r.id, 'session_room_moved', v_me);
$n$);
  if v_def is null then
    raise exception 'move_session_room_reservation_v1 is not where expected' using errcode = 'P0001';
  end if;
  execute v_def;
end
$patch$;

-- ── 4. what cancelling costs, said before it is done ───────────────────────────────────────────────────────────────
-- What member [p_me] owes for cancelling the reservation [p_r] now, in minor units: the share of the price in force, when
-- they are its practitioner and its deadline has passed; 0 for anyone else, in time, or where nothing is owed. The one
-- judge of the question: the cancelling charges it, and the reading beforehand names it.
create or replace function public.session_room_hire_late_due(p_r public.session_room_reservations, p_me uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce((
    select round(h.amount_minor * h.late_share_percent / 100.0)::bigint
      from public.session_room_hires h join public.session_practitioners p on p.id = h.practitioner_id
     where h.reservation_id = p_r.id and h.superseded_at is null and p.member_id = p_me
       -- a request costs nothing to withdraw, unless it stood before and its practitioner moved it after the deadline
       and (p_r.state = 'reserved' or p_r.hire_deadline_kept is not null) and now() > h.cancel_until
       and public.session_room_hire_on(p_r.workspace_id)
       and not public.session_room_hire_employed(p_r.workspace_id, h.practitioner_id, h.starts_at)), 0)
$fn$;
revoke execute on function public.session_room_hire_late_due(public.session_room_reservations, uuid) from public, anon, authenticated;

-- Charges member [p_me], who cancelled the reservation [p_r] (as it stood before), what the cancelling costs; whether
-- anything is owed.
-- restates 1286
create or replace function public.session_room_hire_cancelled(p_r public.session_room_reservations, p_me uuid)
returns boolean language plpgsql volatile security definer set search_path = public as $fn$
declare
  v_owed bigint := public.session_room_hire_late_due(p_r, p_me);
begin
  if v_owed = 0 then
    return false;
  end if;
  insert into public.session_room_hire_charges (workspace_id, reservation_id, kind, customer_member_id, service_id,
    service_date, description, unit, units, unit_price_minor, amount_minor, currency)
  select p_r.workspace_id, p_r.id, 'late_cancellation', h.customer_member_id, h.service_id,
         public.workspace_today(p_r.workspace_id),
         public.session_room_hire_label(h, h.service_id) || ' · ' || h.late_share_percent || ' %',
         'flat', 1, v_owed, v_owed, h.currency
    from public.session_room_hires h where h.reservation_id = p_r.id and h.superseded_at is null
  on conflict (reservation_id) do nothing;
  return true;
end;
$fn$;
revoke execute on function public.session_room_hire_cancelled(public.session_room_reservations, uuid) from public, anon, authenticated;

-- The prices of a reservation, the one in force first, what is charged for it, and what its reader would owe for cancelling
-- it now (null once there is nothing left to cancel); for its practitioner and for finance.
-- restates 1286
create or replace function public.session_room_hire_v1(p_workspace_id uuid, p_reservation_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid := public.session_caller_member(p_workspace_id);
  v_r public.session_room_reservations;
begin
  if v_me is null then
    perform public.refuse('DKN01', null, 'not allowed to read the price of a reservation');
  end if;
  select * into v_r from public.session_room_reservations x where x.workspace_id = p_workspace_id and x.id = p_reservation_id;
  if v_r.id is null
     or not public.session_room_hire_reads(p_workspace_id, v_r.practitioner_id) then
    perform public.refuse('DKO17', '{"reason": "unknown"}'::jsonb, 'no such reservation');
  end if;
  return jsonb_build_object(
    'prices', coalesce((select jsonb_agg(jsonb_build_object('room_id', h.room_id, 'starts_at', h.starts_at, 'ends_at', h.ends_at,
        'unit', h.unit, 'mode', h.mode, 'units', h.units, 'unit_price_minor', h.unit_price_minor, 'amount_minor', h.amount_minor,
        'currency', h.currency, 'cancel_until', h.cancel_until, 'late_share_percent', h.late_share_percent,
        'superseded_at', h.superseded_at) order by h.superseded_at desc nulls first, h.id)
        from public.session_room_hires h where h.workspace_id = p_workspace_id and h.reservation_id = v_r.id), '[]'::jsonb),
    'charge', (select jsonb_build_object('kind', c.kind, 'amount_minor', c.amount_minor, 'currency', c.currency,
        'service_date', c.service_date, 'invoice_id', c.invoice_id, 'invoice_number', i.number, 'held_reason', c.held_reason)
        from public.session_room_hire_charges c left join public.invoices i on i.id = c.invoice_id
       where c.workspace_id = p_workspace_id and c.reservation_id = v_r.id),
    'cancel_now_minor', case when v_r.state <> 'cancelled' and v_r.ends_at > now()
                             then public.session_room_hire_late_due(v_r, v_me) end);
end;
$fn$;
revoke execute on function public.session_room_hire_v1(uuid, uuid) from public, anon;
grant execute on function public.session_room_hire_v1(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1294);
