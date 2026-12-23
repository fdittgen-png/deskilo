-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (no signature an app calls changes. An app of the last release still says that a booking for a person without an account
--  was sent for confirmation; the booking stands all the same.)
--
-- What the business books or charges for a person without an account is settled by the business: that person cannot answer.
--
--   * request_subject_decides: the person a request is about has a say only when they have a login. Without one the
--     validation rule of the business decides alone. Somebody who gets a login has their say from then on.
--     respond_to_event asks it, as whoever reads for whom a request waits does.
--   * A booking made for such a person stands as made. A charge or a payment recorded for them is confirmed at once, and
--     waits only where the business has a rule for it and that rule finds somebody else to decide.
--   * stuck_decisions_v1 lists what was recorded before and waits for nobody, per person, with its amounts;
--     stuck_decisions_settle_v1 books it or drops it, exactly as it was read, by who may decide those requests.
--   * Requests that still wait for a booking cancelled earlier expire: nothing is left to decide, and they carry no money.

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

-- ── 1. who has a say ────────────────────────────────────────────────────────────────────────────────────────────────
-- Whether the person the request [p_event] is about has the say on it: something somebody else did to them, and they have a
-- login to answer with. A request of their own is never theirs to approve.
-- restates 1301
create or replace function public.request_subject_decides(p_event public.events)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_event.type in ('reservation', 'payment', 'service_charge', 'usage_record_delete')
     and p_event.actor_member_id <> p_event.subject_member_id
     and exists (select 1 from public.members m where m.id = p_event.subject_member_id and m.user_id is not null);
$fn$;
revoke execute on function public.request_subject_decides(public.events) from public, anon, authenticated;

-- ── 2. the entry of a confirmed request ─────────────────────────────────────────────────────────────────────────────
-- Writes what the confirmed payment, expense or service charge [p_event] puts on the account of the person it is about.
create or replace function public.event_ledger_entry(p_event public.events)
returns void language plpgsql security definer set search_path = public as $fn$
begin
  if p_event.type in ('payment','expense') then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, occurred_on)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'credit',
      case when p_event.type = 'payment' then 'payment' else 'expense' end,
      (p_event.payload->>'amount_cents')::int,
      coalesce(p_event.payload->>'note', ''),
      coalesce(p_event.payload->>'period', to_char(now(), 'YYYY-MM')),
      p_event.id,
      (p_event.payload->>'paid_on')::date
    );
  elsif p_event.type = 'service_charge' then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description,
       period, event_id, vat_percent)
    values (
      p_event.workspace_id, p_event.subject_member_id, 'charge', 'service',
      (p_event.payload->>'amount_cents')::int,
      (p_event.payload->>'name') || ' x' || (p_event.payload->>'quantity'),
      coalesce(p_event.payload->>'period', to_char(now(), 'YYYY-MM')),
      p_event.id,
      (p_event.payload->>'vat_percent')::numeric
    );
  end if;
end;
$fn$;
revoke execute on function public.event_ledger_entry(public.events) from public, anon, authenticated;

-- ── 3. recorded for a person without a login ────────────────────────────────────────────────────────────────────────
-- Whether the charge or payment [p_event] waits for nobody but whoever recorded it: the person it is about has no login,
-- and the business has no rule for it, or its rule lets whoever recorded it decide alone (request_decided_alone). The
-- payment of a customer who is no member is confirmed by the business as before: an order shows it as awaited until then.
create or replace function public.recorded_event_settles(p_event public.events)
returns boolean language sql stable security definer set search_path = public as $fn$
  select p_event.type in ('payment', 'service_charge')
     and exists (select 1 from public.members m where m.id = p_event.subject_member_id and m.user_id is null and m.status <> 'customer')
     and (not exists (select 1 from public.effective_validation_policy(p_event.workspace_id, p_event.type))
          or public.request_decided_alone(p_event, p_event.actor_member_id));
$fn$;
revoke execute on function public.recorded_event_settles(public.events) from public, anon, authenticated;

-- Confirms the charge or payment [p_event_id] just recorded, when it has nobody to wait for, and says whether it did. The
-- recording functions call it after they checked the right of whoever records; it is on record that it was their decision,
-- and, where a rule exists, that they decided alone. An assistant's recording always waits for a person.
create or replace function public.settle_recorded_event(p_event_id uuid)
returns boolean language plpgsql security definer set search_path = public as $fn$
declare
  v_event public.events;
begin
  select e.* into v_event from public.events e where e.id = p_event_id and e.status = 'pending' for update;
  if v_event.id is null or public.mcp_is_delegated() or not public.recorded_event_settles(v_event) then
    return false;
  end if;
  insert into public.event_decisions (event_id, member_id, decision) values (v_event.id, v_event.actor_member_id, 'accept');
  update public.events set status = 'confirmed', decided_at = now() where id = p_event_id;
  perform public.event_ledger_entry(v_event);
  if exists (select 1 from public.effective_validation_policy(v_event.workspace_id, v_event.type)) then
    perform public.record_sole_decision(v_event.workspace_id, v_event.actor_member_id, 'request_accepted',
      (v_event.payload ->> 'amount_cents')::bigint, null, null, v_event.id);
  end if;
  return true;
end;
$fn$;
revoke execute on function public.settle_recorded_event(uuid) from public, anon, authenticated;

-- ── 4. the functions that decide and record ─────────────────────────────────────────────────────────────────────────
-- Whether the answers given to [p_event] are all its rule asks for: as many yeses as it names, the owner's among them
-- where it asks for that. The say of the person it is about is not part of it.
create or replace function public.request_has_its_yeses(p_event public.events)
returns boolean language sql stable security definer set search_path = public as $fn$
  select (select count(*) from public.event_decisions d where d.event_id = p_event.id and d.decision = 'accept')
           >= greatest(1, coalesce(vp.required_count, 1))
     and (not coalesce(vp.owner_required, false) or exists (
           select 1 from public.event_decisions d join public.members o on o.id = d.member_id
            where d.event_id = p_event.id and d.decision = 'accept' and o.is_owner))
    from (values (1)) one(n)
    left join public.effective_validation_policy(p_event.workspace_id, p_event.type) vp on true;
$fn$;
revoke execute on function public.request_has_its_yeses(public.events) from public, anon, authenticated;

-- Decides the waiting request [p_event_id] for the caller, and applies it once it has every yes it needs.
-- restates 1149: 5 of 216 lines change
CREATE OR REPLACE FUNCTION public.respond_to_event(p_event_id uuid, p_accept boolean)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
  v_caller public.members;
  v_policy record;
  v_subject_decides boolean;
  v_in_pool boolean;
  v_pool_size int;
  v_accepts int;
  v_subject_ok boolean;
  v_sole boolean;
begin
  select e.* into v_event from public.events e where e.id = p_event_id for update;
  -- #4216 -- a booking request the caller may not see is an unknown event.
  if v_event.id is not null
     and not public.booking_event_visible(v_event.workspace_id, v_event.reservation_id) then
    v_event := null;
  end if;
  if v_event.id is null then raise exception 'unknown event' using errcode = 'DKN01', detail = '{"reason": "event"}'; end if;
  if v_event.status <> 'pending' then raise exception 'already decided' using errcode = 'DKD01'; end if;

  select m.* into v_caller from public.members m
    where m.workspace_id = v_event.workspace_id and m.user_id = auth.uid()
      and m.status = 'active';
  if v_caller.id is null then raise exception 'not a member' using errcode = 'DKN01', detail = '{"reason": "member"}'; end if;
  -- #4146 -- a decision needs the right to read the event; the owner always
  -- decides. A request to join is read as its reviewer, never by being its
  -- member (#4143).
  if not v_caller.is_owner
     and public.event_readable_by(v_caller.id, v_event.workspace_id, v_event.type,
           case when v_event.type = 'member_join' then null else v_event.actor_member_id end,
           case when v_event.type = 'member_join' then null else v_event.subject_member_id end) is not true then
    raise exception 'you are not an eligible validator for this event' using errcode = 'DKN01';
  end if;
  if exists (select 1 from public.event_decisions d
              where d.event_id = p_event_id and d.member_id = v_caller.id) then
    raise exception 'you already decided this event' using errcode = 'DKD01';
  end if;

  select * into v_policy from public.effective_validation_policy(v_event.workspace_id, v_event.type);
  if v_policy is null then
    select null::uuid as id, v_event.workspace_id as workspace_id,
           null::text as event_type, 1 as required_count,
           true as admins_may_validate, '{}'::uuid[] as eligible_admin_ids,
           false as owner_required, 'admins'::text as validator_scope,
           false as owner_may_self_validate, false as sequential
      into v_policy;
  end if;

  -- something somebody else did to a person with a login needs that person's yes; never one's own request
  v_subject_decides := public.request_subject_decides(v_event);

  select count(*) into v_pool_size from public.members m
    where m.workspace_id = v_event.workspace_id and m.status = 'active'
      and m.id not in (v_event.actor_member_id, v_event.subject_member_id)
      and (m.is_owner
           or (coalesce(v_policy.validator_scope, 'admins') = 'members')
           or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
               and m.id = any(v_policy.eligible_admin_ids))
           or (coalesce(v_policy.validator_scope, 'admins') = 'admins'
               and m.is_admin and v_policy.admins_may_validate
               and (cardinality(v_policy.eligible_admin_ids) = 0
                    or m.id = any(v_policy.eligible_admin_ids))));

  v_in_pool := (v_caller.is_owner
                or (coalesce(v_policy.validator_scope, 'admins') = 'members')
                or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
                    and v_caller.id = any(v_policy.eligible_admin_ids))
                or (coalesce(v_policy.validator_scope, 'admins') = 'admins'
                    and v_caller.is_admin and v_policy.admins_may_validate
                    and (cardinality(v_policy.eligible_admin_ids) = 0
                         or v_caller.id = any(v_policy.eligible_admin_ids))))
    and (v_caller.id <> v_event.subject_member_id
         or (not v_subject_decides and v_pool_size = 0))
    and (v_caller.id <> v_event.actor_member_id or (v_caller.is_owner and coalesce(v_policy.owner_may_self_validate, false)));
  if v_pool_size = 0
     and (v_caller.id <> v_event.actor_member_id or (v_caller.is_owner and coalesce(v_policy.owner_may_self_validate, false)))
     and (v_caller.is_owner
         or coalesce(v_policy.validator_scope, 'admins') = 'members'
         or (coalesce(v_policy.validator_scope, 'admins') = 'listed'
             and v_caller.id = any(v_policy.eligible_admin_ids))
         or (v_caller.is_admin and v_policy.admins_may_validate)) then
    v_pool_size := 1;
  end if;

  -- the owner's own request, when nobody else can decide it
  v_sole := public.request_decided_alone(v_event, v_caller.id);
  if v_subject_decides and v_caller.id = v_event.subject_member_id then
    null;
  elsif v_in_pool or v_sole then
    null;
  else
    raise exception 'you are not an eligible validator for this event' using errcode = 'DKN01';
  end if;

  insert into public.event_decisions (event_id, member_id, decision)
  values (p_event_id, v_caller.id, case when p_accept then 'accept' else 'reject' end);
  if v_sole then
    perform public.record_sole_decision(v_event.workspace_id, v_caller.id,
      case when p_accept then 'request_accepted' else 'request_declined' end,
      (v_event.payload ->> 'amount_cents')::bigint, null, null, v_event.id);
  end if;

  if not p_accept then
    update public.events set status = 'rejected', decided_at = now()
      where id = p_event_id;
    if v_event.reservation_id is not null then
      update public.reservations set status = 'cancelled'
        where id = v_event.reservation_id and status in ('reserved','checked_in');
    end if;
    if v_event.type = 'member_join' then
      update public.members set status = 'exited'
        where id = v_event.subject_member_id and status = 'pending';
      -- #1119/0204 — and exits with it when refused.
      update public.members p set status = 'exited'
        from public.members d
        join public.workspaces wd on wd.id = d.workspace_id
        join public.workspaces wp on wp.pair_id = wd.pair_id
                                 and wp.environment = 'prod' and wp.id <> wd.id
       where d.id = v_event.subject_member_id
         and wd.environment = 'dev' and wd.pair_id is not null
         and p.workspace_id = wp.id and p.user_id = d.user_id
         and p.status = 'pending'
         and not exists (select 1 from public.events e
                          where e.subject_member_id = p.id
                            and e.type = 'member_join' and e.status = 'pending');
    end if;
    if v_event.type = 'invoice_payment' then
      -- #816 — ONE release, shared with the expiry sweep.
      perform public.release_invoice_payment(v_event.id);
    end if;
    return;
  end if;

  select count(*) into v_accepts from public.event_decisions
    where event_id = p_event_id and decision = 'accept';
  if coalesce(v_policy.sequential, false) then
    update public.events set payload = payload
      || jsonb_build_object('validation_stage', v_accepts + 1)
     where id = p_event_id;
  end if;
  v_subject_ok := not v_subject_decides or v_sole or exists (
    select 1 from public.event_decisions d
    where d.event_id = p_event_id and d.decision = 'accept'
      and d.member_id = v_event.subject_member_id);

  if v_subject_ok and public.request_has_its_yeses(v_event) then
    update public.events set status = 'confirmed', decided_at = now()
      where id = p_event_id;

    if v_event.type in ('payment','expense','service_charge') then
      perform public.event_ledger_entry(v_event);
    elsif v_event.type = 'quota' then
      insert into public.quota_extensions
        (workspace_id, member_id, period, half_days, event_id)
      values (
        v_event.workspace_id, v_event.subject_member_id,
        v_event.payload->>'period',
        (v_event.payload->>'half_days')::int,
        v_event.id
      );
    elsif v_event.type = 'role_change' then
      update public.members
        set is_admin = (v_event.payload->>'make_admin')::boolean
        where id = v_event.subject_member_id;
    elsif v_event.type = 'member_join' then
      update public.members set status = 'active'
        where id = v_event.subject_member_id and status = 'pending';
      -- #1119/0204 — the invitation's prod twin follows the decision.
      update public.members p set status = 'active'
        from public.members d
        join public.workspaces wd on wd.id = d.workspace_id
        join public.workspaces wp on wp.pair_id = wd.pair_id
                                 and wp.environment = 'prod' and wp.id <> wd.id
       where d.id = v_event.subject_member_id
         and wd.environment = 'dev' and wd.pair_id is not null
         and p.workspace_id = wp.id and p.user_id = d.user_id
         and p.status = 'pending'
         and not exists (select 1 from public.events e
                          where e.subject_member_id = p.id
                            and e.type = 'member_join' and e.status = 'pending');
    elsif v_event.type = 'invoice_payment' then
      update public.invoice_matches set status = 'confirmed'
        where event_id = v_event.id;
      if coalesce(v_event.payload->>'additional', 'false') = 'true' then
        update public.invoice_matches m
          set paid_cents = m.paid_cents + jr.amount_cents,
              resolution = jr.resolution,
              note = case when jr.note = '' then m.note else jr.note end,
              payment_ledger_id = jr.payment_ledger_id,
              credit_ledger_id =
                coalesce(jr.credit_ledger_id, m.credit_ledger_id),
              matched_at = now(),
              by_name = jr.by_name
          from public.invoice_match_payments jr
          where jr.event_id = v_event.id
            and m.invoice_id = jr.invoice_id;
      end if;
    elsif v_event.type = 'reservation_delete' then
      update public.reservations set status = 'cancelled'
        where id = (v_event.payload->>'reservation_id')::uuid
          and status in ('reserved','checked_in','completed');
    elsif v_event.type = 'invoice_writeoff' then
      update public.invoice_matches
        set writeoff_at = now(), writeoff_event_id = v_event.id
        where invoice_id = (v_event.payload->>'invoice_id')::uuid
          and resolution = 'under_accepted' and writeoff_at is null;
    end if;
  end if;
end;
$function$;
revoke execute on function public.respond_to_event(uuid, boolean) from public, anon;

do $patch$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.admin_create_reservation_for(uuid, uuid, uuid, timestamptz, timestamptz, uuid)'::regprocedure),
    $o$  update public.events set actor_member_id = v_actor.id, status = 'pending'
$o$,
    $n$  -- a person without a login cannot confirm it: the booking stands as made
  update public.events set actor_member_id = v_actor.id,
         status = case when exists (select 1 from public.members m
                                     where m.id = p_subject_member_id and m.user_id is null) then 'applied' else 'pending' end
$n$);
  if v_def is null then raise exception 'admin_create_reservation_for: the place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_service_charge_v1(uuid, uuid, uuid, uuid, integer, text, integer)'::regprocedure),
    $o$    jsonb_build_object('id', v_id, 'unit_cents', v_unit));
$o$,
    $n$    jsonb_build_object('id', v_id, 'unit_cents', v_unit, 'booked', public.settle_recorded_event(v_id)));
$n$);
  if v_def is null then raise exception 'record_service_charge_v1: the place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_payment(uuid, uuid, integer, text, text, date, text, uuid[], uuid)'::regprocedure),
    $o$  ) returning id into v_event_id;
$o$,
    $n$  ) returning id into v_event_id;
  -- confirmed at once for a person without a login, unless somebody else has to decide it
  perform public.settle_recorded_event(v_event_id);
$n$);
  if v_def is null then raise exception 'record_payment: the place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.record_standalone_payment_v1(uuid, uuid, integer, text, text, date, uuid[], uuid)'::regprocedure),
    $o$  returning id into v_event_id;
$o$,
    $n$  returning id into v_event_id;
  -- as record_payment; what the holder of a billing access declares is for the business to confirm
  if v_grant is null then
    perform public.settle_recorded_event(v_event_id);
  end if;
$n$);
  if v_def is null then raise exception 'record_standalone_payment_v1: the place to change is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end;
$patch$;
revoke execute on function public.admin_create_reservation_for(uuid, uuid, uuid, timestamptz, timestamptz, uuid) from public, anon;
revoke execute on function public.record_service_charge_v1(uuid, uuid, uuid, uuid, integer, text, integer) from public, anon;
revoke execute on function public.record_payment(uuid, uuid, integer, text, text, date, text, uuid[], uuid) from public, anon;
revoke execute on function public.record_standalone_payment_v1(uuid, uuid, integer, text, text, date, uuid[], uuid) from public, anon;

-- ── 5. what waits for nobody ────────────────────────────────────────────────────────────────────────────────────────
-- The waiting charges and payments of people without a login that nobody else is going to answer: the business has no rule
-- for them, its rule lets whoever recorded it decide alone, or it has every yes the rule asks for. mine says whether the member [p_me] may decide
-- it, by the rule that decides such a request. A customer who is no member is left out, as in recorded_event_settles.
create or replace function public.stuck_decision_events(p_workspace_id uuid, p_me uuid)
returns table(event_id uuid, subject_member_id uuid, kind text, amount_minor bigint, mine boolean)
language sql stable security definer set search_path = public as $fn$
  select e.id, e.subject_member_id, e.type, coalesce((e.payload ->> 'amount_cents')::bigint, 0),
         exists (select 1 from public.request_deciders(e) d where d.member_id = p_me)
           or public.request_decided_alone(e, p_me)
           or (e.actor_member_id = p_me and coalesce(vp.owner_may_self_validate, false)
               and exists (select 1 from public.members o where o.id = p_me and o.status = 'active' and o.is_owner))
    from public.events e
    join public.members m on m.id = e.subject_member_id and m.user_id is null and m.status <> 'customer'
    left join public.effective_validation_policy(e.workspace_id, e.type) vp on true
   where e.workspace_id = p_workspace_id and e.status = 'pending' and e.type in ('payment', 'service_charge')
     and (public.recorded_event_settles(e) or public.request_has_its_yeses(e));
$fn$;
revoke execute on function public.stuck_decision_events(uuid, uuid) from public, anon, authenticated;

-- What the member [p_me] may decide of it, one entry per person: how many charges and payments, their amounts, and a
-- revision that names exactly these requests and amounts.
create or replace function public.stuck_decisions_json(p_workspace_id uuid, p_me uuid)
returns jsonb language sql stable security definer set search_path = public as $fn$
  select coalesce(jsonb_agg(to_jsonb(p) order by p.member_id), '[]'::jsonb)
    from (select s.subject_member_id as member_id,
                 count(*) filter (where s.kind = 'service_charge') as charges,
                 coalesce(sum(s.amount_minor) filter (where s.kind = 'service_charge'), 0) as charges_minor,
                 count(*) filter (where s.kind = 'payment') as payments,
                 coalesce(sum(s.amount_minor) filter (where s.kind = 'payment'), 0) as payments_minor,
                 md5(string_agg(s.event_id || ':' || s.amount_minor, ',' order by s.event_id)) as revision
            from public.stuck_decision_events(p_workspace_id, p_me) s
           where s.mine
           group by s.subject_member_id) p;
$fn$;
revoke execute on function public.stuck_decisions_json(uuid, uuid) from public, anon, authenticated;

-- What was recorded for people without a login and never booked, as far as the caller may decide it.
create or replace function public.stuck_decisions_v1(p_workspace_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  perform public.mcp_require_native();
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null then
    raise exception 'not an active member' using errcode = 'DKN01';
  end if;
  return jsonb_build_object('people', public.stuck_decisions_json(p_workspace_id, v_me));
end
$fn$;
revoke execute on function public.stuck_decisions_v1(uuid) from public, anon;
grant execute on function public.stuck_decisions_v1(uuid) to authenticated;

alter table public.command_request drop constraint command_request_command_check,
  add constraint command_request_command_check
    check (command in ('sell_credit', 'buy_package', 'submit_expense', 'distribute_expense', 'billing_customer_create',
                       'space_rental_book', 'service_charge', 'move_reservation', 'withdraw_event', 'stuck_decisions'));

-- Books ([p_book]) or drops what the caller read for the person [p_member_id]: [p_revision] names it. It is refused when it
-- is something else by now. Each request is decided as respond_to_event decides it, by the caller. One the caller already
-- said yes to is booked when it has every yes its rule asks for; it is not dropped, an answer given stands. The answer
-- says what was decided, how many of this person's charges and payments stay and whom they wait for, as far as the caller
-- may read them. The same request id again answers the first outcome.
create or replace function public.stuck_decisions_settle_v1(
  p_workspace_id uuid, p_request_id uuid, p_member_id uuid, p_revision text, p_book boolean)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_done jsonb;
  v_seen jsonb;
  v_event public.events;
  v_ids uuid[] := '{}';
  v_names boolean;
  v_stayed jsonb;
begin
  perform public.mcp_require_native();
  select m.id into v_me from public.members m
   where m.workspace_id = p_workspace_id and m.user_id = auth.uid() and m.status = 'active';
  if v_me is null or p_book is null then
    raise exception 'not allowed to decide these requests' using errcode = 'DKN01';
  end if;
  -- one decision at a time on what waits for this person
  perform 1 from public.events e
    where e.workspace_id = p_workspace_id and e.subject_member_id = p_member_id and e.status = 'pending'
      and e.type in ('payment', 'service_charge')
    order by e.id for update;
  -- a repeated request answers the first outcome, whatever still waits for somebody else
  v_done := public.command_request_begin(p_workspace_id, p_request_id, 'stuck_decisions',
    md5(jsonb_build_array(auth.uid(), p_member_id, p_revision, p_book)::text));
  if v_done is not null then return v_done; end if;
  select p into v_seen from jsonb_array_elements(public.stuck_decisions_json(p_workspace_id, v_me)) p
   where p ->> 'member_id' = p_member_id::text;
  if v_seen is null and exists (
       select 1 from public.stuck_decision_events(p_workspace_id, v_me) s where s.subject_member_id = p_member_id) then
    raise exception 'not allowed to decide these requests' using errcode = 'DKN01';
  end if;
  if v_seen is null or v_seen ->> 'revision' is distinct from p_revision then
    raise exception 'what waits for this person changed since it was read' using errcode = 'DK409';
  end if;
  for v_event in
    select e.* from public.events e
      join public.stuck_decision_events(p_workspace_id, v_me) s on s.event_id = e.id
     where s.subject_member_id = p_member_id and s.mine
     order by e.id
  loop
    if not exists (select 1 from public.event_decisions d where d.event_id = v_event.id and d.member_id = v_me) then
      perform public.respond_to_event(v_event.id, p_book);
    elsif p_book and public.request_has_its_yeses(v_event) then
      update public.events set status = 'confirmed', decided_at = now() where id = v_event.id;
      perform public.event_ledger_entry(v_event);
    end if;
    v_ids := v_ids || v_event.id;
  end loop;
  v_names := public.has_permission(p_workspace_id, 'viewDirectory') or public.has_permission(p_workspace_id, 'manageMembers');
  select jsonb_build_object('stayed', count(distinct e.id), 'who', coalesce(jsonb_agg(distinct w.name) filter (where w.name is not null), '[]'::jsonb))
    into v_stayed
    from public.events e
    left join lateral jsonb_array_elements_text(public.request_waits_json(e, v_me, v_names) -> 'who') w(name) on true
   where e.workspace_id = p_workspace_id and e.subject_member_id = p_member_id and e.status = 'pending'
     and e.type in ('payment', 'service_charge')
     and public.event_readable(e.workspace_id, e.type, e.actor_member_id, e.subject_member_id);
  return public.command_request_end(p_workspace_id, p_request_id, v_stayed || (
    select jsonb_build_object('member_id', p_member_id, 'booked', p_book,
             'charges', count(*) filter (where e.type = 'service_charge'),
             'charges_minor', coalesce(sum((e.payload ->> 'amount_cents')::bigint) filter (where e.type = 'service_charge'), 0),
             'payments', count(*) filter (where e.type = 'payment'),
             'payments_minor', coalesce(sum((e.payload ->> 'amount_cents')::bigint) filter (where e.type = 'payment'), 0))
      from public.events e where e.id = any(v_ids) and e.status <> 'pending'));
end
$fn$;
revoke execute on function public.stuck_decisions_settle_v1(uuid, uuid, uuid, text, boolean) from public, anon;
grant execute on function public.stuck_decisions_settle_v1(uuid, uuid, uuid, text, boolean) to authenticated;

-- ── 6. the requests of bookings cancelled earlier ───────────────────────────────────────────────────────────────────
update public.events e
   set status = 'expired', decided_at = now()
  from public.reservations r
 where r.id = e.reservation_id and r.status = 'cancelled'
   and e.status = 'pending' and e.type in ('reservation', 'space_reservation');

select public.set_deskilo_schema_version(1310);
