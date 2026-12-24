-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: transforming
-- apps: additive
-- (two new commands and three new columns; an app of the last release that ends a contract of the business through
--  cancel_expense_schedule is refused with DKX13, a code it reads, and nothing is changed)
--
-- A recurring supplier cost falls on the right days, changes its price from a day on, and ends.
--
--   * A due date is an anchor day plus k intervals, counted from the anchor each time: 31 January, 28 February,
--     31 March, 30 April. The anchor is starts_on, or anchor_on when a schedule continues another one at a new price.
--     expense_schedule_due works out the k-th date, expense_schedule_index the first k on or after a day.
--   * expense_schedule_run writes the due periods of ONE schedule up to a day given to it. The sweep, the saving of a
--     contract, a lease's charge and settlement and a rented room all call it, so their past periods exist when the
--     command answers. The day is the business's own (workspace_today).
--   * expense_schedule_cut takes the open periods after a day away: a lease's charge replaced by a later one, a lease
--     and a contract that end expect nothing after their last day.
--   * change_business_contract_v1 gives a contract another price from a period on; end_business_contract_v1 ends it on
--     a day. Both keep the contract's identity (contract_id) and every period a bill is matched to.
--   * cancel_expense_schedule ends a person's own schedule; a contract has its own command.
--   * Whoever manages the purchases reads the contracts of the business itself and their periods. The costs of leases
--     and rented rooms are read as before.
--   * Rent and Subscriptions join the categories every business starts with.
--
-- Nothing here writes a payment, an invoice, a tax amount or an entry on a member's account.

-- audience: all row readers
alter table public.expense_schedules
  add column if not exists anchor_on date,
  add column if not exists end_reason text not null default '',
  add column if not exists ended_by_member_id uuid;
alter table public.expense_schedules
  add constraint expense_schedules_end_reason_check check (char_length(end_reason) <= 300),
  add constraint expense_schedules_ended_by_same_workspace foreign key (workspace_id, ended_by_member_id)
    references public.members (workspace_id, id) on delete set null (ended_by_member_id);
comment on column public.expense_schedules.anchor_on is
  'The day the due dates are counted from; null: starts_on. Set where a schedule continues another at a new price.';
comment on column public.expense_schedules.end_reason is 'Why a contract of the business was ended, as typed; may be empty.';
comment on column public.expense_schedules.ended_by_member_id is 'Who ended a contract of the business.';

-- ── the dates ───────────────────────────────────────────────────────────────────────────────────────────

-- The k-th due date (k from 0) of a rhythm anchored on a day. Counted from the anchor each time, so a day a short
-- month does not have comes back in the next long one.
create or replace function public.expense_schedule_due(p_anchor date, p_unit text, p_every int, p_k int)
returns date language sql immutable set search_path = public as $fn$
  select (p_anchor + case p_unit
    when 'day' then make_interval(days => p_k * p_every)
    when 'week' then make_interval(weeks => p_k * p_every)
    when 'month' then make_interval(months => p_k * p_every)
    else make_interval(years => p_k * p_every) end)::date;
$fn$;
revoke execute on function public.expense_schedule_due(date, text, int, int) from public, anon, authenticated;

-- The smallest k whose due date is on or after a day.
create or replace function public.expense_schedule_index(p_anchor date, p_unit text, p_every int, p_from date)
returns int language plpgsql immutable set search_path = public as $fn$
declare
  v_months int := (extract(year from p_from)::int - extract(year from p_anchor)::int) * 12
                  + extract(month from p_from)::int - extract(month from p_anchor)::int;
  v_k int;
begin
  -- a first guess that is never too late; the loop then steps over the one or two dates it may be early
  v_k := greatest(0, case p_unit
    when 'day' then (p_from - p_anchor) / p_every
    when 'week' then (p_from - p_anchor) / (7 * p_every)
    when 'month' then v_months / p_every
    else v_months / (12 * p_every) end);
  while public.expense_schedule_due(p_anchor, p_unit, p_every, v_k) < p_from loop
    v_k := v_k + 1;
  end loop;
  return v_k;
end;
$fn$;
revoke execute on function public.expense_schedule_index(date, text, int, date) from public, anon, authenticated;

-- ── the one core ────────────────────────────────────────────────────────────────────────────────────────

-- Writes the due periods of one active schedule up to the day p_today, then settles its state: ended once its end or
-- its count is reached, otherwise its next due day. Answers how many periods it wrote. Rights and feature switches are
-- the caller's.
create or replace function public.expense_schedule_run(p_schedule_id uuid, p_today date)
returns int language plpgsql security definer set search_path = public as $fn$
declare
  s public.expense_schedules;
  v_anchor date;
  v_k int;
  v_due date;
  v_done int;
  v_total int := 0;
  v_ended boolean;
begin
  select * into s from public.expense_schedules where id = p_schedule_id for update;
  if s.id is null or s.status <> 'active' or s.next_due is null then return 0; end if;
  v_anchor := coalesce(s.anchor_on, s.starts_on);
  v_k := public.expense_schedule_index(v_anchor, s.unit, s.every, s.next_due);
  v_done := s.occurrences_done;
  loop
    v_due := public.expense_schedule_due(v_anchor, s.unit, s.every, v_k);
    v_ended := (s.ends_on is not null and v_due > s.ends_on)
            or (s.repeat_count is not null and v_done >= s.repeat_count);
    exit when v_ended or v_due > p_today;
    insert into public.expense_occurrences
      (schedule_id, workspace_id, member_id, due_on, amount_cents, note)
    values (s.id, s.workspace_id, s.member_id, v_due, s.amount_cents, s.description)
    on conflict (schedule_id, due_on) do nothing;
    if found then v_total := v_total + 1; end if;
    v_done := v_done + 1;
    v_k := v_k + 1;
  end loop;
  update public.expense_schedules
     set occurrences_done = v_done,
         next_due = case when v_ended then null else v_due end,
         status = case when v_ended then 'ended' else status end
   where id = s.id;
  return v_total;
end;
$fn$;
revoke execute on function public.expense_schedule_run(uuid, date) from public, anon, authenticated;

-- Takes the periods of a schedule after its last day away
-- and ends the schedule when its next period would fall after that day. A period a bill is matched to stays; one whose
-- match was reversed keeps that history and is no longer expected. Answers how many expected periods went.
create or replace function public.expense_schedule_cut(p_schedule_id uuid, p_last date)
returns int language plpgsql security definer set search_path = public as $fn$
declare
  v_dropped int;
  v_rejected int;
begin
  delete from public.expense_occurrences o
   where o.schedule_id = p_schedule_id and o.due_on > p_last
     and not exists (select 1 from public.purchase_commitment_matches x where x.occurrence_id = o.id);
  get diagnostics v_dropped = row_count;
  update public.expense_occurrences o set status = 'rejected'
   where o.schedule_id = p_schedule_id and o.due_on > p_last and o.status <> 'rejected'
     and public.expense_occurrence_matched_cents(o.id) = 0;
  get diagnostics v_rejected = row_count;
  update public.expense_schedules s
     set status = 'ended', next_due = null,
         occurrences_done = (select count(*) from public.expense_occurrences o
                              where o.schedule_id = s.id and o.status <> 'rejected')
   where s.id = p_schedule_id and s.status = 'active' and s.next_due > p_last;
  return v_dropped + v_rejected;
end;
$fn$;
revoke execute on function public.expense_schedule_cut(uuid, date) from public, anon, authenticated;

-- restates 0141 with the feature switch of 0227: the body for one schedule is expense_schedule_run, and the day is the business's own
-- Writes the due periods of every active schedule: of one business for an active member, of all for the server's clock.
create or replace function public.sweep_expense_schedules(p_workspace_id uuid default null)
returns int language plpgsql security definer set search_path = public as $fn$
declare
  v_s record;
  v_total int := 0;
begin
  if auth.uid() is not null then
    if p_workspace_id is null then raise exception 'workspace required' using errcode = 'DKX13', detail = 'request'; end if;
    if not exists (select 1 from public.members m
                    where m.workspace_id = p_workspace_id
                      and m.user_id = auth.uid() and m.status = 'active') then
      raise exception 'not an active member' using errcode = 'DKN01';
    end if;
  end if;

  for v_s in
    select s.id, public.workspace_today(w.id) as today from public.expense_schedules s
      join public.workspaces w on w.id = s.workspace_id
     where s.status = 'active'
       and s.next_due <= public.workspace_today(w.id)
       and (p_workspace_id is null or s.workspace_id = p_workspace_id)
       and public.feature_effective_in(w.feature_flags, 'scheduledExpenses')
     order by s.id
  loop
    v_total := v_total + public.expense_schedule_run(v_s.id, v_s.today);
  end loop;
  return v_total;
end;
$fn$;
revoke execute on function public.sweep_expense_schedules(uuid) from public, anon;
grant execute on function public.sweep_expense_schedules(uuid) to authenticated;

-- BEGIN UPGRADE 1365_recurring_cost_dates.sql
-- The next day of every live schedule, worked out again by the number of periods it has written: a contract from
-- 31 January that has written 31 January, 28 February and 28 March continues on 30 April. "The first date after the
-- last one" would give it a second March, on the 31st. What is written stays. Only a day within the month is ever lost
-- to a short month, so a schedule whose count and next day name different months (its rows were brought in another way)
-- is left as it is.
update public.expense_schedules s
   set next_due = public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done)
 where s.status = 'active' and s.next_due is not null and s.unit in ('month', 'year')
   and s.next_due <> public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done)
   and date_trunc('month', s.next_due) =
       date_trunc('month', public.expense_schedule_due(s.starts_on, s.unit, s.every, s.occurrences_done));
-- END UPGRADE

-- ── the commands that open a contract's schedule write its past periods at once ─────────────────────────
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if position(p_old in p_def) = 0 then return null; end if;
  return replace(p_def, p_old, p_new);
end;
$f$;
revoke execute on function pg_temp.anchor_replace(text, text, text) from public, anon;

do $migration$
declare
  v_def text;
begin
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.save_business_contract_v1(uuid, jsonb, uuid)'::regprocedure),
    $o$  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_save', v_digest,$o$,
    $n$  perform public.expense_schedule_run(v_id, public.workspace_today(p_workspace_id));
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_save', v_digest,$n$);
  if v_def is null then raise exception '1365: save_business_contract_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.settle_lease_charges_v1(uuid, uuid, integer, date, date, bigint, date, uuid)'::regprocedure),
    $o$    returning id into v_schedule;$o$,
    $n$    returning id into v_schedule;
    perform public.expense_schedule_run(v_schedule, public.workspace_today(l.workspace_id));$n$);
  if v_def is null then raise exception '1365: settle_lease_charges_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  -- The charge replaced expects nothing from the new one's first day on. A lease needs the scheduled expenses, but a
  -- change held for a confirmation may be applied after they were switched off: its periods then wait for the sweep.
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.add_lease_term_v1(uuid, uuid, integer, text, text, integer, integer, date, uuid)'::regprocedure),
    $o$    update public.expense_schedules set ends_on = p_effective_from - 1 where id = v_prev.schedule_id;$o$,
    $n$    update public.expense_schedules set ends_on = p_effective_from - 1 where id = v_prev.schedule_id;
    perform public.expense_schedule_cut(v_prev.schedule_id, p_effective_from - 1);$n$);
  v_def := pg_temp.anchor_replace(v_def,
    $o$          p_effective_from, v_schedule, v_me);$o$,
    $n$          p_effective_from, v_schedule, v_me);
  if public.feature_effective(l.workspace_id, 'scheduledExpenses') then
    perform public.expense_schedule_run(v_prev.schedule_id, public.workspace_today(l.workspace_id));
    perform public.expense_schedule_run(v_schedule, public.workspace_today(l.workspace_id));
  end if;$n$);
  if v_def is null then raise exception '1365: add_lease_term_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  -- a lease that ended before today has its later periods written already: they go
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.give_lease_notice_v1(uuid, uuid, integer, date, date, text, uuid)'::regprocedure),
    $o$   where es.id in (select t.schedule_id from public.lease_terms t where t.lease_id = l.id);$o$,
    $n$   where es.id in (select t.schedule_id from public.lease_terms t where t.lease_id = l.id);
  perform public.expense_schedule_cut(t.schedule_id, p_effective_end) from public.lease_terms t where t.lease_id = l.id;$n$);
  if v_def is null then raise exception '1365: give_lease_notice_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  -- a rented room does not need the scheduled expenses, so its periods are written only while they are switched on
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.room_rental_commitment_sync()'::regprocedure),
    $o$          'workspace_contract', new.id);$o$,
    $n$          'workspace_contract', new.id);
  if public.feature_effective(new.workspace_id, 'scheduledExpenses') then
    perform public.expense_schedule_run(es.id, public.workspace_today(new.workspace_id))
       from public.expense_schedules es
      where es.contract_id = new.id and es.origin = 'workspace_contract' and es.status = 'active';
  end if;$n$);
  if v_def is null then raise exception '1365: room_rental_commitment_sync anchor missing' using errcode = 'P0001'; end if;
  execute v_def;

  -- a period no longer expected (its contract ended before it, its match was reversed) is not listed as open
  v_def := pg_temp.anchor_replace(
    pg_get_functiondef('public.purchase_commitment_page_v1(uuid, uuid, date, integer)'::regprocedure),
    $o$       and o.workspace_id = p_workspace_id$o$,
    $n$       and o.workspace_id = p_workspace_id and o.status <> 'rejected'$n$);
  if v_def is null then raise exception '1365: purchase_commitment_page_v1 anchor missing' using errcode = 'P0001'; end if;
  execute v_def;
end;
$migration$;

-- ── a new price, and the end ────────────────────────────────────────────────────────────────────────────

-- The member who may act on the contracts of the business; refused DKN01 without the right managePurchases.
create or replace function public.business_contract_actor(p_workspace_id uuid)
returns uuid language plpgsql stable security definer set search_path = public as $fn$
declare
  v_me uuid;
begin
  select mem.id into v_me from public.members mem
   where mem.workspace_id = p_workspace_id and mem.user_id = auth.uid() and mem.status = 'active';
  if v_me is null or not public.has_permission(p_workspace_id, 'managePurchases') then
    raise exception 'only whoever manages the purchases changes a contract of the business' using errcode = 'DKN01';
  end if;
  return v_me;
end;
$fn$;
revoke execute on function public.business_contract_actor(uuid) from public, anon, authenticated;

-- Whether a schedule is a contract of the business itself: its contract is a schedule, not a lease or a rented room.
create or replace function public.is_business_contract(p_schedule_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.expense_schedules s
                   join public.expense_schedules root on root.id = s.contract_id and root.contract_id = root.id
                  where s.id = p_schedule_id and s.origin = 'workspace_contract');
$fn$;
revoke execute on function public.is_business_contract(uuid) from public, anon, authenticated;

-- Holds the matching of bills in this business and reads one price of a contract for a change; refused DKX13 with
-- schedule (not a contract of this business) or lease (its lease or its rented room decides).
create or replace function public.business_contract_for_update(p_workspace_id uuid, p_schedule_id uuid)
returns public.expense_schedules language plpgsql security definer set search_path = public as $fn$
declare
  s public.expense_schedules;
begin
  -- the lock match_purchase_commitments_v1 takes: no bill is matched to a period while it goes
  perform pg_advisory_xact_lock(hashtext(p_workspace_id::text));
  select * into s from public.expense_schedules
   where id = p_schedule_id and workspace_id = p_workspace_id and origin = 'workspace_contract' for update;
  if s.id is null then
    raise exception 'unknown contract of the business' using errcode = 'DKX13', detail = 'schedule';
  end if;
  if not public.is_business_contract(s.id) then
    raise exception 'this cost belongs to a lease or a rented room, and changes there' using errcode = 'DKX13', detail = 'lease';
  end if;
  return s;
end;
$fn$;
revoke execute on function public.business_contract_for_update(uuid, uuid) from public, anon, authenticated;

-- What the bills matched to one period cover: zero without a match, and once every match is reversed.
create or replace function public.expense_occurrence_matched_cents(p_occurrence_id uuid)
returns bigint language sql stable security definer set search_path = public as $fn$
  select coalesce(sum(x.allocated_cents), 0)::bigint
    from public.purchase_commitment_matches x where x.occurrence_id = p_occurrence_id;
$fn$;
revoke execute on function public.expense_occurrence_matched_cents(uuid) from public, anon, authenticated;

-- Gives a contract of the business another price from the first period due on or after a day. The price in force ends
-- the day before that period and a new schedule of the same contract continues from it, on the same days of the month.
-- Answers {id (the new schedule), contract_id, previous_id, effective_from (the first day at the new price)}.
create or replace function public.change_business_contract_v1(
  p_workspace_id uuid, p_schedule_id uuid, p_amount_cents bigint, p_effective_from date, p_request_id uuid
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_digest text;
  v_done jsonb;
  s public.expense_schedules;
  v_id uuid := gen_random_uuid();
  v_anchor date;
  v_first int;   -- k of this price's first period
  v_before int;  -- how many periods stay at the old price
  v_k int;       -- k of the first period at the new price
  v_from date;
  v_today date := public.workspace_today(p_workspace_id);
begin
  v_me := public.business_contract_actor(p_workspace_id);
  if not public.feature_effective(p_workspace_id, 'purchases')
     or not public.feature_effective(p_workspace_id, 'scheduledExpenses') then
    raise exception 'purchases and scheduled expenses are switched on together for a contract' using errcode = '0A000';
  end if;
  if p_request_id is null then
    raise exception 'a change is sent with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  if coalesce(p_amount_cents, 0) not between 1 and 999999999 then
    raise exception 'the amount is a whole number of cents above zero' using errcode = 'DKX13', detail = 'amount';
  end if;
  if p_effective_from is null then
    raise exception 'a new price counts from a day' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  v_digest := md5(v_me::text || coalesce(p_schedule_id::text, '') || p_amount_cents::text || p_effective_from::text);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_change', v_digest);
  if v_done is not null then return v_done; end if;

  s := public.business_contract_for_update(p_workspace_id, p_schedule_id);
  if s.status <> 'active' then
    raise exception 'an ended price has no period left to change' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  if s.amount_cents = p_amount_cents then
    raise exception 'this is the price the contract has' using errcode = 'DKX13', detail = 'amount';
  end if;
  -- a bill already matched keeps the price it was matched at; an earlier price is not rewritten behind the later one
  if exists (select 1 from public.expense_occurrences o
               join public.expense_schedules es on es.id = o.schedule_id
              where es.contract_id = s.contract_id and es.workspace_id = p_workspace_id and o.due_on >= p_effective_from
                and (es.id <> s.id or public.expense_occurrence_matched_cents(o.id) <> 0)) then
    raise exception 'a period on or after that day is matched or has its own price' using errcode = 'DKX13', detail = 'effective_from';
  end if;

  v_anchor := coalesce(s.anchor_on, s.starts_on);
  v_first := public.expense_schedule_index(v_anchor, s.unit, s.every, s.starts_on);
  select count(*)::int into v_before from public.expense_occurrences o
   where o.schedule_id = s.id and o.due_on < p_effective_from;
  -- by the periods written, never by the day alone: a period once written a few days early still is that period
  v_k := greatest(v_first + v_before,
                  public.expense_schedule_index(v_anchor, s.unit, s.every, greatest(p_effective_from, s.starts_on)));
  v_from := public.expense_schedule_due(v_anchor, s.unit, s.every, v_k);
  if (s.ends_on is not null and v_from > s.ends_on)
     or (s.repeat_count is not null and v_k - v_first >= s.repeat_count) then
    raise exception 'no period is left from that day on' using errcode = 'DKX13', detail = 'effective_from';
  end if;
  perform pg_advisory_xact_lock(hashtextextended('business_contract:' || p_workspace_id::text || s.supplier_id::text, 0));
  if exists (select 1 from public.expense_schedules es
              where es.workspace_id = p_workspace_id and es.supplier_id = s.supplier_id and es.contract_id is not null
                and es.contract_id <> s.contract_id
                and es.amount_cents = p_amount_cents and es.unit = s.unit and es.every = s.every
                and es.status in ('pending', 'active')) then
    raise exception 'this supplier already has a live contract of this amount and rhythm' using errcode = 'DKX14';
  end if;

  insert into public.expense_schedules
    (id, workspace_id, member_id, supplier_id, title, description, amount_cents, starts_on, ends_on, unit, every,
     repeat_count, status, next_due, origin, contract_id, anchor_on, vat, text_facts)
  values (v_id, s.workspace_id, s.member_id, s.supplier_id, s.title, s.description, p_amount_cents::int, v_from, s.ends_on,
          s.unit, s.every, s.repeat_count - (v_k - v_first), 'active', v_from, 'workspace_contract', s.contract_id,
          v_anchor, s.vat, s.text_facts);
  -- a period whose match was reversed keeps that history: it moves to the new price instead of being written again
  with numbered as (
    select o.id, v_first - 1 + (row_number() over (order by o.due_on))::int as k
      from public.expense_occurrences o where o.schedule_id = s.id
  )
  update public.expense_occurrences o
     set schedule_id = v_id, amount_cents = p_amount_cents::int,
         due_on = public.expense_schedule_due(v_anchor, s.unit, s.every, n.k)
    from numbered n
   where n.id = o.id and o.due_on >= p_effective_from
     and exists (select 1 from public.purchase_commitment_matches x where x.occurrence_id = o.id);
  delete from public.expense_occurrences o where o.schedule_id = s.id and o.due_on >= p_effective_from;

  if v_from <= s.starts_on then
    -- every period of the old price moved: it keeps its row, and never writes again
    update public.expense_schedules
       set status = 'ended', next_due = null, ends_on = starts_on, occurrences_done = 0
     where id = s.id;
  else
    update public.expense_schedules
       set ends_on = v_from - 1, occurrences_done = v_before,
           next_due = public.expense_schedule_due(v_anchor, s.unit, s.every, v_first + v_before)
     where id = s.id;
    perform public.expense_schedule_run(s.id, v_today);
  end if;
  perform public.expense_schedule_run(v_id, v_today);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_change', v_digest,
    jsonb_build_object('id', v_id, 'contract_id', s.contract_id, 'previous_id', s.id, 'effective_from', v_from));
end;
$fn$;
revoke execute on function public.change_business_contract_v1(uuid, uuid, bigint, date, uuid) from public, anon;
grant execute on function public.change_business_contract_v1(uuid, uuid, bigint, date, uuid) to authenticated;

-- Ends a contract of the business on a day, every price of it. The periods expected after that day go; one a bill is
-- matched to stays. An end the contract already has earlier is kept. It asks for no switched-on feature: whoever
-- switched the recurring costs off can still end what runs.
-- Answers {id, contract_id, ends_on, removed (how many expected periods went)}.
create or replace function public.end_business_contract_v1(
  p_workspace_id uuid, p_schedule_id uuid, p_ends_on date, p_reason text, p_request_id uuid
) returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_me uuid;
  v_reason text := btrim(coalesce(p_reason, ''));
  v_digest text;
  v_done jsonb;
  s public.expense_schedules;
  es public.expense_schedules;
  v_removed int := 0;
  v_ends date;
begin
  v_me := public.business_contract_actor(p_workspace_id);
  if p_request_id is null then
    raise exception 'an end is sent with its request id' using errcode = 'DKX13', detail = 'request';
  end if;
  if p_ends_on is null then
    raise exception 'a contract ends on a day' using errcode = 'DKX13', detail = 'ends_on';
  end if;
  if char_length(v_reason) > 300 then
    raise exception 'the reason is at most 300 characters' using errcode = 'DKX13', detail = 'reason';
  end if;
  v_digest := md5(v_me::text || coalesce(p_schedule_id::text, '') || p_ends_on::text || v_reason);
  v_done := public.purchase_request_begin(p_workspace_id, p_request_id, 'business_contract_end', v_digest);
  if v_done is not null then return v_done; end if;

  s := public.business_contract_for_update(p_workspace_id, p_schedule_id);
  for es in
    select * from public.expense_schedules
     where contract_id = s.contract_id and workspace_id = p_workspace_id order by id for update
  loop
    v_removed := v_removed + public.expense_schedule_cut(es.id, p_ends_on);
    update public.expense_schedules
       set ends_on = greatest(starts_on, least(coalesce(ends_on, p_ends_on), p_ends_on)),
           end_reason = case when es.status = 'active' or es.id = s.id then v_reason else end_reason end,
           ended_by_member_id = case when es.status = 'active' or es.id = s.id then v_me else ended_by_member_id end
     where id = es.id;
    perform public.expense_schedule_run(es.id, public.workspace_today(p_workspace_id));
    update public.expense_schedules
       set occurrences_done = (select count(*) from public.expense_occurrences o
                                where o.schedule_id = es.id and o.status <> 'rejected')
     where id = es.id and status = 'ended';
  end loop;
  select max(c.ends_on) into v_ends from public.expense_schedules c
   where c.contract_id = s.contract_id and c.workspace_id = p_workspace_id and c.starts_on <= greatest(p_ends_on, s.starts_on);
  return public.purchase_request_end(p_workspace_id, p_request_id, 'business_contract_end', v_digest,
    jsonb_build_object('id', s.id, 'contract_id', s.contract_id, 'ends_on', least(v_ends, p_ends_on), 'removed', v_removed));
end;
$fn$;
revoke execute on function public.end_business_contract_v1(uuid, uuid, date, text, uuid) from public, anon;
grant execute on function public.end_business_contract_v1(uuid, uuid, date, text, uuid) to authenticated;

-- restates 0141: a contract is refused, everything else is as it was
-- Ends a person's own schedule. A contract of the business ends through end_business_contract_v1, the cost of a lease
-- or a rented room with its lease or room: both are refused DKX13 (contract, lease).
create or replace function public.cancel_expense_schedule(p_schedule_id uuid)
returns void language plpgsql security definer set search_path = public as $fn$
declare
  v_s public.expense_schedules;
begin
  select * into v_s from public.expense_schedules where id = p_schedule_id;
  if v_s.id is null then raise exception 'unknown schedule' using errcode = 'DKX13', detail = 'schedule'; end if;
  if not (exists (select 1 from public.members m
                   where m.id = v_s.member_id and m.user_id = auth.uid())
          or public.has_permission(v_s.workspace_id, 'approveExpenses')) then
    raise exception 'not allowed' using errcode = 'DKN01';
  end if;
  if v_s.origin = 'workspace_contract' then
    raise exception 'a contract ends where it is managed' using errcode = 'DKX13',
      detail = case when public.is_business_contract(v_s.id) then 'contract' else 'lease' end;
  end if;
  update public.expense_schedules set status = 'ended' where id = p_schedule_id;
end;
$fn$;
revoke execute on function public.cancel_expense_schedule(uuid) from public, anon;
grant execute on function public.cancel_expense_schedule(uuid) to authenticated;

-- ── who reads ───────────────────────────────────────────────────────────────────────────────────────────

-- Whether the caller reads a schedule as a contract of the business itself: they manage the purchases of its business,
-- and it is no lease's and no rented room's. The policies below ask it, as they may not look into their own table;
-- false for a schedule that does not exist.
create or replace function public.reads_business_contract(p_schedule_id uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.expense_schedules s
                  where s.id = p_schedule_id and s.origin = 'workspace_contract'
                    and public.has_permission(s.workspace_id, 'managePurchases'))
     and public.is_business_contract(p_schedule_id);
$fn$;
revoke execute on function public.reads_business_contract(uuid) from public, anon;
grant execute on function public.reads_business_contract(uuid) to authenticated;

-- A person reads their own schedules, whoever approves expenses or views the finances those of the business, and
-- whoever manages the purchases the contracts of the business itself, whoever made them. The origin and the right are
-- asked first, so that few rows need the look at the contract.
alter policy expense_schedules_select on public.expense_schedules using (
  exists (select 1 from public.members m where m.id = member_id and m.user_id = (select auth.uid()))
  or public.has_permission(workspace_id, 'approveExpenses')
  or public.has_permission(workspace_id, 'viewFinances')
  or (origin = 'workspace_contract' and public.has_permission(workspace_id, 'managePurchases')
      and public.reads_business_contract(id)));

-- The periods are read as their schedules are.
alter policy expense_occurrences_select on public.expense_occurrences using (
  exists (select 1 from public.members m where m.id = member_id and m.user_id = (select auth.uid()))
  or public.has_permission(workspace_id, 'approveExpenses')
  or public.has_permission(workspace_id, 'viewFinances')
  or (public.has_permission(workspace_id, 'managePurchases') and public.reads_business_contract(schedule_id)));

-- ── the categories every business starts with ───────────────────────────────────────────────────────────

-- restates 0998: Rent and Subscriptions join; a business that has a category of that name, in one of the app's
-- languages, gets no second one
-- Gives a business the built-in categories it lacks: (code, order, retired, the names a business may have typed).
create or replace function public.expense_categories_seed(p_workspace_id uuid)
returns void language sql security definer set search_path = public as $fn$
  insert into public.expense_categories (workspace_id, code, built_in, sort_order, retired_at)
  select p_workspace_id, b.code, true, b.ord, case when b.retired then now() end
    from (values ('coffee', 10, false, '{}'::text[]), ('supplies', 20, false, '{}'), ('equipment', 30, false, '{}'),
                 ('rent', 34, false, '{rent,miete,loyer,alquiler,affitto}'),
                 ('subscriptions', 36, false, '{subscriptions,abonnements,suscripciones,abbonamenti}'),
                 ('other', 40, false, '{}'), ('scheduled', 50, true, '{}')) as b (code, ord, retired, names)
   where not exists (select 1 from public.expense_categories c
                      where c.workspace_id = p_workspace_id and lower(btrim(c.label)) = any (b.names))
  on conflict (workspace_id, code) do nothing;
$fn$;
revoke execute on function public.expense_categories_seed(uuid) from public, anon, authenticated;

select public.expense_categories_seed(w.id) from public.workspaces w;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1365);
