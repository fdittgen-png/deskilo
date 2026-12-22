-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (session_book_core gains a last parameter with a default; it is called by the server only. An app of the last release
--  books and checks in as before; the desk and the door are no longer refused for a missing pass there either, and the
--  roster it reads carries facts it does not show)
--
-- A place of a class that nobody paid for is open: the desk sees it as owed and settles it.
--
--   * A place is open when its session has a price, it is booked, attended or a no-show, nothing paid it, and the session
--     is no appointment (those are invoiced on their own path). session_place_open_minor is the one answer. Owed by
--     nobody: a place cancelled, in time or late; a no-show where the business's rules say it costs nothing; a place whose
--     session was given back after a late check-in; a place bought online while its purchase still runs. A place booked
--     before its class had a price stays free, because its session has none.
--   * Whoever books at the desk for somebody else, and the door, try the pass first and leave the place open when there is
--     nothing to take, with the session passes off too. A person who books or walks in for themselves, and an assistant
--     acting for somebody, are refused as before (DKO03, or payment_needed with the passes off): session_may_leave_open
--     decides it for both ways, and only session_book_once_core and session_walk_in_core pass its answer on (p_may_owe).
--   * session_place_settle_v1 settles an open place: 'pass' takes from what the person holds, 'invoice' issues one invoice
--     of the class through the path a pass is sold by, with the service's VAT rate, the VAT inside the price. A voided
--     invoice opens the place again: it is read from the invoice, so there is nothing to write when one is voided. A
--     credit note does not: it is a decision that the person owes nothing.
--   * A place cancelled in time, called off by the business, or a no-show that costs nothing, owes nothing: what paid
--     comes back, and an invoice of the place is credited whole, in the name of who issued it.
--   * The minimum number of people of a class counts who is checked in already.
--
-- Locks. A booking, a cancellation and a settlement take the person's lock, then the session, then the booking. After
-- them comes either what the person holds, or the lock under which the business issues its invoices. Check-in, no-show
-- and the close of the attendance take the session and then the booking. A pass sold meanwhile takes none of the first
-- three: a settlement sees it once it is committed and active, or says that nothing pays. A void takes the invoice alone.
-- Refusals: DKO14 settled, nothing_open, purchase_running, unknown; DKO03; DKO07 currency; DKI01; DKN01; DKO10.

alter table public.session_requests drop constraint if exists session_requests_operation_check;
alter table public.session_requests
  add constraint session_requests_operation_check
    check (operation in ('book', 'cancel', 'check_in', 'attendance', 'late_check_in', 'walk_in', 'book_for_client',
                         'substitute', 'give_back', 'reassign', 'join_request', 'join_decide', 'join_withdraw',
                         'room_reserve', 'room_move', 'room_cancel', 'place_settle'));

-- ── 1. what a place owes, and what paid it ──────────────────────────────────────────────────────────────────────────
-- What paid for place [p_booking_id]: the pass, trial or membership used, with the sessions left on one that counts them;
-- the invoice of the class; or a purchase still under way online. Null when nothing did.
create or replace function public.session_place_paid_by(p_booking_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(
    (select jsonb_build_object('kind', e.product ->> 'kind', 'name', e.product ->> 'name',
                               'left', case when e.unit = 'session' then e.sessions_left end)
       from public.session_entitlement_uses u join public.session_entitlements e on e.id = u.entitlement_id
      where b.paid_kind = 'session_entitlement' and u.id = b.paid_ref),
    (select jsonb_build_object('kind', 'invoice', 'invoice_id', i.id, 'number', i.number,
                               'credited', i.total_cents + coalesce((select sum(c.total_cents) from public.invoices c
                                 where c.workspace_id = i.workspace_id and c.credit_of_invoice_id = i.id
                                   and c.voided_at is null), 0) <= 0)
       from public.invoices i where b.paid_kind = 'invoice' and i.id = b.paid_ref and i.voided_at is null),
    (select jsonb_build_object('kind', 'purchase') from public.session_place_purchases pp
      where pp.booking_id = b.id and pp.state = 'held' limit 1))
    from public.session_bookings b where b.id = p_booking_id;
$fn$;
revoke execute on function public.session_place_paid_by(uuid) from public, anon, authenticated;

-- The amount place [p_booking_id] owes, VAT inside, in minor units of its session's currency; null when it owes nothing.
create or replace function public.session_place_open_minor(p_booking_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select s.offered_price_minor
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id
   where b.id = p_booking_id and s.offered_price_minor > 0 and s.origin <> 'appointment'
     and b.state in ('booked', 'attended', 'no_show')
     and public.session_place_paid_by(b.id) is null
     -- the rules the place was booked under say what a no-show costs
     and not (b.state = 'no_show' and exists (
           select 1 from public.session_rule_versions r
            where r.workspace_id = b.workspace_id and r.service_id = s.service_id and r.version = b.rule_version
              and r.rules ->> 'no_show_cost' = 'nothing'))
     -- an accepted late check-in gave the session back: the business decided that it costs nothing
     and not exists (select 1 from public.session_entitlement_uses u where u.booking_id = b.id and u.state = 'given_back');
$fn$;
revoke execute on function public.session_place_open_minor(uuid) from public, anon, authenticated;

-- The payment facts of place [p_booking_id] for whoever may see them: what is open, what paid, and whether the person
-- holds something that would pay it.
create or replace function public.session_place_payment(p_booking_id uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select jsonb_build_object('open_minor', o.minor, 'currency', s.currency,
                            'paid_by', public.session_place_paid_by(b.id),
                            'pass_held', o.minor is not null and public.feature_effective(b.workspace_id, 'sessionPasses')
                                         and public.session_entitlement_covers(b.workspace_id, b.member_id, b.session_id))
    from public.session_bookings b join public.sessions s on s.workspace_id = b.workspace_id and s.id = b.session_id,
         lateral (select public.session_place_open_minor(b.id) as minor) o
   where b.id = p_booking_id;
$fn$;
revoke execute on function public.session_place_payment(uuid) from public, anon, authenticated;

-- restates 1228
CREATE OR REPLACE FUNCTION public.session_roster_core(p_workspace_id uuid, p_session_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_s public.sessions;
  -- who sees what a place costs and what paid it: whoever manages the billing or the services, never an assistant
  v_money boolean := not public.mcp_is_delegated() and (public.has_permission(p_workspace_id, 'manageBilling')
                                                        or public.has_permission(p_workspace_id, 'manageServices'));
begin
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
             || case when v_money then public.session_place_payment(b.id) else '{}'::jsonb end
             order by coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, ''), b.id)
        from public.session_bookings b join public.members m on m.id = b.member_id
       where b.workspace_id = p_workspace_id and b.session_id = v_s.id
         and b.state in ('booked', 'held', 'attended', 'no_show')), '[]'::jsonb));
end;
$function$;
revoke execute on function public.session_roster_core(uuid, uuid) from public, anon, authenticated;

-- ── 2. the desk and the door leave a place open ─────────────────────────────────────────────────────────────────────
-- Whether the caller may leave a place of [p_member_id] open: a person acting themselves, never an assistant, and for
-- somebody else. The desk and the door both ask it, so the same people are refused without a pass on either way.
create or replace function public.session_may_leave_open(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select not public.mcp_is_delegated() and p_member_id is distinct from public.session_caller_member(p_workspace_id);
$fn$;
revoke execute on function public.session_may_leave_open(uuid, uuid) from public, anon, authenticated;

-- Whether the caller books for [p_member_id] as the desk: they book for anyone, and may leave this place open. The door
-- does not ask the first: whoever checks people in lets a person in, also without the right to book for everybody.
create or replace function public.session_desk_books(p_workspace_id uuid, p_member_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.session_books_for_anyone(p_workspace_id) and public.session_may_leave_open(p_workspace_id, p_member_id);
$fn$;
revoke execute on function public.session_desk_books(uuid, uuid) from public, anon, authenticated;

-- Takes what pays for place [p_booking_id] from what the person holds. With nothing to take the booking is refused
-- (DKO03), or left open when [p_may_owe]; with the session passes off nothing is taken from a pass the desk cannot see.
create or replace function public.session_place_take(p_workspace_id uuid, p_booking_id uuid, p_may_owe boolean)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if p_may_owe and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    return;
  end if;
  perform public.session_entitlement_take(p_workspace_id, p_booking_id);
exception when sqlstate 'DKO03' then
  if not p_may_owe then
    raise;
  end if;
end;
$fn$;
revoke execute on function public.session_place_take(uuid, uuid, boolean) from public, anon, authenticated;

drop function if exists public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz);
-- restates 1296: 7 of 106 lines change
CREATE OR REPLACE FUNCTION public.session_book_core(p_workspace_id uuid, p_session_id uuid, p_member_id uuid, p_may_wait boolean, p_at_door boolean DEFAULT false, p_hold_until timestamp with time zone DEFAULT NULL::timestamp with time zone, p_may_owe boolean DEFAULT false)
 RETURNS session_bookings
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
    -- bought rather than paid from what the person holds: the offer becomes a hold until the purchase is settled
    if p_hold_until is not null then
      update public.session_bookings set state = 'held', held_until = p_hold_until, offered_until = null
       where id = v_b.id returning * into v_b;
      return v_b;
    end if;
    if coalesce(v_s.offered_price_minor, 0) > 0 then
      perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
    end if;
    update public.session_bookings set state = 'booked', offered_until = null where id = v_b.id returning * into v_b;
    return v_b;
  end if;
  if not p_at_door and public.session_join_mode(v_s) = 'request'
     and coalesce(current_setting('deskilo.session_join_accepting', true), '') <> 'on'
     and not public.session_books_for_anyone(p_workspace_id) then
    perform public.refuse('DKO08', '{"reason": "request_needed"}'::jsonb, 'This class takes requests — send a request');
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
  -- a priced session without the session passes would be a debt nobody approved, unless the desk or the door books it
  if coalesce(v_s.offered_price_minor, 0) > 0 and not p_may_owe
     and not public.feature_effective(p_workspace_id, 'sessionPasses') then
    perform public.refuse('DKO08', '{"reason": "payment_needed"}'::jsonb, 'this session is paid for and nothing here pays for it');
  end if;
  -- a person checked in holds their place: once people come in (from the check-in's opening on), they count
  v_live := public.session_places_taken(v_s.id);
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
  -- a held place counts as taken from here on, so the session's lock gives a last place to one hold or one booking
  insert into public.session_bookings (workspace_id, session_id, member_id, state, held_until, rule_version, cancel_deadline)
  values (p_workspace_id, v_s.id, p_member_id, case when p_hold_until is null then 'booked' else 'held' end, p_hold_until,
          v_version.version, v_s.starts_at - make_interval(hours => (v_rules ->> 'cancel_hours')::int))
  returning * into v_b;
  -- what pays, in the same transaction: nothing to take refuses the whole booking (DKO03), or leaves the place open when
  -- the desk or the door books it; a held place is paid by its purchase once settled
  if coalesce(v_s.offered_price_minor, 0) > 0 and p_hold_until is null then
    perform public.session_place_take(p_workspace_id, v_b.id, p_may_owe);
  end if;
  return v_b;
end;
$function$;
revoke execute on function public.session_book_core(uuid, uuid, uuid, boolean, boolean, timestamptz, boolean)
  from public, anon, authenticated;

-- restates 1093
CREATE OR REPLACE FUNCTION public.session_book_once_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_b public.session_bookings;
begin
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'book',
    md5(concat_ws('|', auth.uid(), p_session_id, p_member_id)));
  if v_done is not null then
    return v_done;
  end if;
  v_b := public.session_book_core(p_workspace_id, p_session_id, p_member_id, true,
                                   p_may_owe => public.session_desk_books(p_workspace_id, p_member_id));
  return public.session_request_end(p_workspace_id, p_request_id, jsonb_build_object('booking_id', v_b.id, 'state', v_b.state,
    'waiting_position', v_b.waiting_position, 'rule_version', v_b.rule_version, 'cancel_deadline', v_b.cancel_deadline,
    'paid_ref', v_b.paid_ref, 'replayed', false));
end;
$function$;
revoke execute on function public.session_book_once_core(uuid, uuid, uuid, uuid) from public, anon, authenticated;

-- restates 1228
CREATE OR REPLACE FUNCTION public.session_walk_in_core(p_workspace_id uuid, p_request_id uuid, p_session_id uuid, p_member_id uuid, p_client jsonb)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_done jsonb;
  v_member uuid;
  v_b public.session_bookings;
  v_in jsonb;
begin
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
    v_b := public.session_book_core(p_workspace_id, p_session_id, v_member, false, true,
                                   p_may_owe => public.session_may_leave_open(p_workspace_id, v_member));
  end if;
  v_in := public.session_check_in_core(p_workspace_id, md5(p_request_id::text || ':in')::uuid, v_b.id, 'roster');
  return public.session_request_end(p_workspace_id, p_request_id, (v_in - 'replayed') || jsonb_build_object(
    'member_id', v_member,
    'person', (select coalesce(nullif(public.account_display_name(m.user_id), ''), m.managed_name, '')
                 from public.members m where m.id = v_member),
    'replayed', false));
end;
$function$;
revoke execute on function public.session_walk_in_core(uuid, uuid, uuid, uuid, jsonb) from public, anon, authenticated;

-- ── 3. settling a place ─────────────────────────────────────────────────────────────────────────────────────────────
-- The invoice of the class of place [p_booking_id], for the person who holds it: one line, the service at the session's
-- price with the VAT inside, dated the day of the class. The two functions that write it ask for the right to issue
-- invoices and refuse an incomplete one with what is missing (DKI01), as they do when a pass is sold.
create or replace function public.session_place_invoice(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid)
returns uuid language plpgsql security definer set search_path = public as $fn$
declare
  v_member uuid;
  v_s public.sessions;
  v_sv public.services;
  v_w public.workspaces;
  v_draft jsonb;
begin
  select * into v_w from public.workspaces w where w.id = p_workspace_id;
  select b.member_id into v_member from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  select s.* into v_s from public.sessions s join public.session_bookings b on b.session_id = s.id
   where s.workspace_id = p_workspace_id and b.id = p_booking_id;
  select * into v_sv from public.services sv where sv.workspace_id = p_workspace_id and sv.id = v_s.service_id;
  if v_s.currency is distinct from v_w.currency_code then
    perform public.refuse('DKO07', '{"reason": "currency"}'::jsonb, 'a class is invoiced in the business''s currency');
  end if;
  v_draft := public.save_standalone_invoice_draft_v1(p_workspace_id, null, null, v_member,
    (v_s.starts_at at time zone coalesce(nullif(v_w.timezone, ''), 'UTC'))::date, public.workspace_today(p_workspace_id), '', '',
    jsonb_build_array(jsonb_strip_nulls(jsonb_build_object(
      'description', v_sv.name, 'quantity', '1',
      'unit_price', trim_scale(v_s.offered_price_minor::numeric
                               / power(10::numeric, public.currency_minor_digits(v_s.currency)))::text,
      'basis', 'gross', 'supply', 'general', 'base_quantity', '1',
      'unit', jsonb_build_object('code', 'piece', 'label', 'pc', 'un_ece_code', 'H87'),
      'service_id', v_sv.id, 'vat_rate_id', v_sv.vat_rate_id))));
  -- the draft is new for each attempt, so its issue has a request id of its own, made from the settlement's
  return (public.issue_standalone_invoice_v1(p_workspace_id, (v_draft ->> 'draft_id')::uuid, (v_draft ->> 'revision')::int,
                                             md5('place_settle:' || p_request_id::text)::uuid) ->> 'invoice_id')::uuid;
end;
$fn$;
revoke execute on function public.session_place_invoice(uuid, uuid, uuid) from public, anon, authenticated;

-- Settles the open place [p_booking_id]: [p_how] 'pass' takes from what the person holds, 'invoice' issues the invoice of
-- the class. Asked twice, at once or later and under any request id, the place is settled once and the first settlement
-- answers; asked the other way meanwhile, it is refused (DKO14 settled). Whoever manages the billing or the services
-- settles; an invoice asks for the right to issue invoices as well.
create or replace function public.session_place_settle_v1(p_workspace_id uuid, p_request_id uuid, p_booking_id uuid, p_how text)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_done jsonb;
  v_b public.session_bookings;
  v_paid jsonb;
  v_kind text;
  v_before boolean;
  v_invoice uuid;
begin
  -- the rights before any replay: a person who lost them learns nothing from a request they sent before
  if not public.feature_effective(p_workspace_id, 'sessions') or public.mcp_is_delegated()
     or not (public.has_permission(p_workspace_id, 'manageBilling') or public.has_permission(p_workspace_id, 'manageServices'))
     or (p_how = 'invoice' and not public.has_permission(p_workspace_id, 'issueInvoices')) then
    perform public.refuse('DKN01', null, 'settling this place is not allowed');
  end if;
  select * into v_b from public.session_bookings b where b.workspace_id = p_workspace_id and b.id = p_booking_id;
  if p_request_id is null or coalesce(p_how, '') not in ('pass', 'invoice') or v_b.id is null then
    perform public.refuse('DKO14', '{"reason": "unknown"}'::jsonb, 'no such place, or no such way to settle it');
  end if;
  v_done := public.session_request_begin(p_workspace_id, p_request_id, 'place_settle',
                                         md5(concat_ws('|', auth.uid(), p_booking_id, p_how)));
  if v_done is not null then
    return v_done;
  end if;
  -- the order a booking and a cancellation take: the person, the session, the place
  perform pg_advisory_xact_lock(hashtextextended('session_member:' || v_b.member_id::text, 0));
  perform 1 from public.sessions s where s.workspace_id = p_workspace_id and s.id = v_b.session_id for update;
  perform 1 from public.session_bookings b where b.id = v_b.id for update;
  v_paid := public.session_place_paid_by(v_b.id);
  v_kind := v_paid ->> 'kind';
  v_before := v_paid is not null;
  if v_kind = 'purchase' then
    perform public.refuse('DKO14', '{"reason": "purchase_running"}'::jsonb, 'this place is being paid online');
  end if;
  if v_before and (v_kind = 'invoice') <> (p_how = 'invoice') then
    perform public.refuse('DKO14', jsonb_build_object('reason', 'settled', 'paid_by', v_kind), 'this place is settled already');
  end if;
  if not v_before then
    if public.session_place_open_minor(v_b.id) is null then
      perform public.refuse('DKO14', '{"reason": "nothing_open"}'::jsonb, 'this place owes nothing');
    end if;
    if p_how = 'invoice' then
      v_invoice := public.session_place_invoice(p_workspace_id, p_request_id, v_b.id);
      update public.session_bookings set paid_kind = 'invoice', paid_ref = v_invoice where id = v_b.id;
    elsif public.feature_effective(p_workspace_id, 'sessionPasses') then
      perform public.session_entitlement_take(p_workspace_id, v_b.id);
    else
      perform public.refuse('DKN01', null, 'the session passes are off');
    end if;
    v_paid := public.session_place_paid_by(v_b.id);
  end if;
  return public.session_request_end(p_workspace_id, p_request_id,
    jsonb_build_object('booking_id', v_b.id, 'paid_by', v_paid, 'replayed', v_before));
end;
$fn$;
revoke execute on function public.session_place_settle_v1(uuid, uuid, uuid, text) from public, anon;
grant execute on function public.session_place_settle_v1(uuid, uuid, uuid, text) to authenticated;

-- ── 4. a place that owes nothing any more ───────────────────────────────────────────────────────────────────────────
-- Credits the invoice of the class of place [p_booking_id] whole, once the place is cancelled or a no-show that costs
-- nothing. The credit note is issued in the name of who issued the invoice: the person who cancels holds no such right.
-- A credit note that cannot be written (credit notes switched off, a part credited before) never stops a cancellation:
-- the invoice then stands for the business to credit, and the answer says so.
create or replace function public.session_place_invoice_back(p_workspace_id uuid, p_booking_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_invoice public.invoices;
  v_actor public.members;
begin
  select i.* into v_invoice from public.session_bookings b join public.invoices i on i.id = b.paid_ref
   where b.workspace_id = p_workspace_id and b.id = p_booking_id and b.paid_kind = 'invoice'
     and b.state in ('cancelled', 'no_show') and i.voided_at is null;
  if v_invoice.id is null or (public.session_place_paid_by(p_booking_id) ->> 'credited')::boolean then
    return jsonb_build_object('given_back', false);
  end if;
  select * into v_actor from public.members m where m.id = v_invoice.issuer_member_id;
  begin
    return jsonb_build_object('given_back', true, 'credit_note_id',
      public.invoice_credit_note_whole_core(p_workspace_id, v_invoice.id, v_actor,
                                            md5('place_invoice_back:' || v_invoice.id::text)::uuid));
  exception when raise_exception or integrity_constraint_violation or data_exception or sqlstate 'DKI01' or sqlstate 'DKI03'
              or sqlstate 'DKI04' then
    return jsonb_build_object('given_back', false, 'credit_open', true);
  end;
end;
$fn$;
revoke execute on function public.session_place_invoice_back(uuid, uuid) from public, anon, authenticated;

-- restates 1123
CREATE OR REPLACE FUNCTION public.session_entitlement_give_back(p_workspace_id uuid, p_booking_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_use public.session_entitlement_uses;
begin
  select * into v_use from public.session_entitlement_uses u
   where u.workspace_id = p_workspace_id and u.booking_id = p_booking_id and u.state = 'used' for update;
  if v_use.id is null then
    -- nothing was taken from a pass: an invoice of the place alone is credited instead
    return public.session_place_invoice_back(p_workspace_id, p_booking_id);
  end if;
  update public.session_entitlement_uses set state = 'given_back', given_back_at = now() where id = v_use.id;
  -- what paid for the session comes back to it; its validity stays as it is
  update public.session_entitlements set sessions_left = sessions_left + v_use.units
   where id = v_use.entitlement_id and sessions_left is not null;
  update public.session_bookings set paid_kind = null, paid_ref = null where id = p_booking_id and paid_ref = v_use.id;
  return jsonb_build_object('given_back', true, 'use_id', v_use.id, 'entitlement_id', v_use.entitlement_id);
end;
$function$;
revoke execute on function public.session_entitlement_give_back(uuid, uuid) from public, anon, authenticated;

-- restates 1078
CREATE OR REPLACE FUNCTION public.session_offers_tick()
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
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
               or (select count(*) from public.session_bookings b where b.session_id = v_s.id
                                                                       and b.state in ('booked', 'held', 'attended'))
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
$function$;
revoke execute on function public.session_offers_tick() from public, anon, authenticated;
grant execute on function public.session_offers_tick() to service_role;

select public.set_deskilo_schema_version(1297);
