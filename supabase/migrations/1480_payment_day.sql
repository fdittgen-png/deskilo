-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- 1480 -- a customer's payment counts on the day the money came.
--
-- The part of a payment that is put on an invoice counted from the moment of the entry: a transfer of 30 July that was entered on
-- 6 August stood in the journal and in the VAT return of August, also while July was open.
--   * invoice_payment_day is the one place that says from when a part counts: the day the money came, never before the day of the
--     invoice, in the open period where that day is closed or its VAT return is filed. Deposits keep their own rule in it.
--   * Triggers apply it, so no writer can forget it: when a part is recorded, and when a waiting one is approved. The match of the
--     invoice keeps the day of its last payment.
--   * invoice_match_payments.booked_at holds the moment of the entry or the approval, and marks the parts that follow this rule. What was
--     recorded before has none, is read as before and keeps its day.
--   * What read matched_at as the order of the entries reads booked_at first; the statement and the period check read a part from the
--     day it counts.

alter table public.invoice_match_payments add column booked_at timestamptz; -- audience: all row readers
comment on column public.invoice_match_payments.booked_at is
  'when the part was entered, or approved; matched_at is then the day from which it counts (invoice_payment_day). Null: it waits for its approval, or was recorded before that rule and matched_at is the moment of the entry';

-- ── 1. the rule ──
-- Whether nothing more may be dated on [p_day]: its books are closed, or its VAT return is filed. Filing
-- closes the books only where the business keeps periods, and they can be opened again; a payment dated into the filed month would then
-- count in a return that was sent without it.
create function public.payment_day_closed(p_workspace_id uuid, p_day date)
returns boolean language sql stable security definer set search_path = public as $fn$
  select public.book_period_closed(p_workspace_id, p_day)
      or exists (select 1 from public.vat_declarations d
                  where d.workspace_id = p_workspace_id and d.status = 'filed' and p_day between d.period_start and d.period_end);
$fn$;
revoke execute on function public.payment_day_closed(uuid, date) from public, anon, authenticated;

-- The moment from which payment [p_payment_ledger_id] counts on invoice [p_invoice_id]: noon, in the business's time zone, of the day
-- the money came. Null: it counts from now, because the money came today, that day is closed, or no money came (a credit).
create function public.invoice_payment_day(p_invoice_id uuid, p_payment_ledger_id uuid)
returns timestamptz language sql stable security definer set search_path = public as $fn$
  with facts as (
    select w.id as ws, coalesce(nullif(w.timezone, ''), 'UTC') as tz, i.issued_at, le.occurred_on, le.category,
           public.book_local_day(w.id, i.issued_at) as invoice_day,
           -- the VAT of a deposit that was asked falls due with its money, also when that came before the document
           public.deposit_vat_on_receipt(coalesce(nullif(i.legal_snapshot ->> 'seller_country', ''), w.country_code))
             and exists (select 1 from jsonb_array_elements(i.lines) l where l #>> '{commercial,deposit,role}' = 'asked')
           -- and the deposit invoice of an order is made from the very money that came
           or exists (select 1 from public.customer_quote_deposits d where d.invoice_id = i.id and d.payment_ledger_id = le.id) as deposit
      from public.invoices i
      join public.workspaces w on w.id = i.workspace_id
      join public.ledger_entries le on le.id = p_payment_ledger_id
     where i.id = p_invoice_id
  ), counted as (
    select f.*, case when f.deposit then f.occurred_on when f.category = 'payment' then greatest(f.occurred_on, f.invoice_day) end as day from facts f
  )
  select case when c.deposit or c.day > c.invoice_day then (c.day + time '12:00') at time zone c.tz
              -- on the day of the invoice itself, but after it: a statement shows the invoice first
              else greatest((c.day + time '12:00') at time zone c.tz, c.issued_at + make_interval(secs => 0.000001)) end
    from counted c
   where c.occurred_on is not null and c.day < public.workspace_today(c.ws) and not public.payment_day_closed(c.ws, c.day);
$fn$;
revoke execute on function public.invoice_payment_day(uuid, uuid) from public, anon, authenticated;

-- ── 2. who applies it ──
-- A part that is recorded gets its day, unless it waits for an approval. A row that brings a moment of its own is the copy of a record
-- (an import, a restore) and stays as it is.
create function public.invoice_part_dated()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  if new.booked_at is not null or new.matched_at < now()
     or exists (select 1 from public.events e where e.id = new.event_id and e.status = 'pending') then
    return new;
  end if;
  new.matched_at := coalesce(public.invoice_payment_day(new.invoice_id, new.payment_ledger_id), new.matched_at);
  -- the clock, not the transaction: two parts entered in one go keep their order
  new.booked_at := clock_timestamp();
  return new;
end
$fn$;
revoke execute on function public.invoice_part_dated() from public, anon, authenticated;
create trigger invoice_match_payments_dated before insert on public.invoice_match_payments
  for each row execute function public.invoice_part_dated();
-- the deposits are in the rule above
drop trigger invoice_match_payments_deposit_day on public.invoice_match_payments;
drop function public.deposit_payment_day();

-- A part that waited is approved: it counts from the day the money came, or from now where that day is closed by now.
create function public.invoice_part_dated_on_approval()
returns trigger language plpgsql security definer set search_path = public as $fn$
begin
  update public.invoice_match_payments p
     set matched_at = coalesce(public.invoice_payment_day(p.invoice_id, p.payment_ledger_id), now()), booked_at = clock_timestamp()
   where p.event_id = new.id and p.booked_at is null;
  return null;
end
$fn$;
revoke execute on function public.invoice_part_dated_on_approval() from public, anon, authenticated;
create trigger invoice_part_dated_on_approval after update of status on public.events
  for each row when (new.type = 'invoice_payment' and old.status = 'pending' and new.status = 'confirmed')
  execute function public.invoice_part_dated_on_approval();

-- The match of an invoice carries the day of its last payment, also when an earlier one is entered after it. Its name puts it before
-- book_period_match_guard, which judges the day it leaves.
create function public.invoice_match_last_day()
returns trigger language plpgsql security definer set search_path = public as $fn$
declare
  v_last timestamptz;
  v_dated bigint;
begin
  if new.status = 'pending' then return new; end if;
  if tg_op = 'INSERT' then
    if new.matched_at < now() then return new; end if;
  elsif not (new.paid_cents > old.paid_cents or old.status = 'pending') then
    return new;
  end if;
  select max(p.matched_at), sum(p.amount_cents) into v_last, v_dated
    from public.invoice_match_payments p where p.invoice_id = new.invoice_id and p.booked_at is not null;
  if v_last is null then return new; end if;
  -- what was paid under the former rule keeps its day where that is the later one
  if tg_op = 'UPDATE' and old.status <> 'pending' and new.paid_cents > v_dated then v_last := greatest(v_last, old.matched_at); end if;
  new.matched_at := v_last;
  return new;
end
$fn$;
revoke execute on function public.invoice_match_last_day() from public, anon, authenticated;
create trigger apply_last_payment_day before insert or update on public.invoice_matches
  for each row execute function public.invoice_match_last_day();

-- ── 3. what reads it ──
-- The parts of these customers that count before [p_cutoff]: the ones known then, and the ones entered or approved later whose money
-- came before it. The statement of a day so agrees with the journal of that day.
create function public.invoice_members_counted_payments_at(p_workspace_id uuid, p_member_ids uuid[], p_cutoff timestamptz)
returns setof public.invoice_match_payments language plpgsql stable security definer set search_path = public as $fn$
begin
  return query
  with known as materialized (
    select h.* from public.invoice_members_match_payments_at(p_workspace_id, p_member_ids, p_cutoff) h
  ), counted as materialized (
    select p.* from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id and p.booked_at is not null and p.matched_at < p_cutoff
       -- what the history holds is read from it, so the period check still sees a part that was changed behind it
       and not exists (select 1 from known k where k.id = p.id and k.booked_at is not null)
       and (p.invoice_id = any (array(select i.id from public.invoices i where i.workspace_id = p_workspace_id and i.member_id = any (p_member_ids)))
            or p.payment_ledger_id = any (array(select le.id from public.ledger_entries le
                                                 where le.workspace_id = p_workspace_id and le.member_id = any (p_member_ids) and le.kind = 'credit')))
  )
  select c.* from counted c
  union all
  select k.* from known k where not exists (select 1 from counted c where c.id = k.id);
end
$fn$;
revoke execute on function public.invoice_members_counted_payments_at(uuid, uuid[], timestamptz) from public, anon, authenticated;

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text) returns text language sql as $fn$
  select case when (length(p_def) - length(replace(p_def, p_old, ''))) = length(p_old) then replace(p_def, p_old, p_new) end
$fn$;
-- Restates the function [p_function] with each text of [p_pairs] replaced by the one after it; an anchor that is not there exactly
-- once stops the file.
create or replace function pg_temp.patch(p_function text, p_pairs text[]) returns void language plpgsql as $fn$
declare
  v text := pg_get_functiondef(p_function::regprocedure);
begin
  for i in 1 .. cardinality(p_pairs) / 2 loop
    v := pg_temp.anchor_replace(v, p_pairs[2 * i - 1], p_pairs[2 * i]);
    if v is null then raise exception '%: its anchor is not there exactly once: %', p_function, p_pairs[2 * i - 1] using errcode = 'DK409'; end if;
  end loop;
  execute v;
end
$fn$;

-- the payments of an invoice: a dated one stands on its day, in the turn in which it was entered, so the ones before it keep their
-- number and their share of a grouping
select pg_temp.patch('public.invoice_standing_payments(uuid)', array[
  $old$p.amount_cents::bigint as amount, p.matched_at,
$old$,
  $new$p.amount_cents::bigint as amount, p.matched_at, p.booked_at,
$new$,
  $old$case when row_number() over (partition by p.invoice_id order by p.matched_at, p.id) = 1 and not w.late$old$,
  $new$case when p.booked_at is not null then p.matched_at
                when row_number() over (partition by p.invoice_id order by p.booked_at is not null, p.matched_at, p.id) = 1 and not w.late$new$,
  $old$select exists (select 1 from public.book_periods bp$old$,
  $new$select p.booked_at is null and exists (select 1 from public.book_periods bp$new$,
  $old$r.late, 1 as rank, r.matched_at, r.id
$old$,
  $new$r.late, 1 as rank, r.matched_at, r.id, coalesce(r.booked_at, r.moment) as turn, r.booked_at is not null as dated
$new$,
  $old$false, 0, m.matched_at, null
$old$,
  $new$false, 0, m.matched_at, null, m.matched_at, false
$new$,
  $old$order by l.rank, l.moment,$old$,
  $new$order by l.rank, l.turn,$new$,
  $old$order by c.rank, c.moment,$old$,
  $new$order by c.rank, c.turn,$new$,
  $old$when s.pos = s.n and not s.late then$old$,
  $new$when s.pos = s.n and not s.late and not s.dated then$new$,
  $old$-- booked on another day than it was recorded, because it waited for its approval: the day the money came in
         case when s.rank = 1 and public.book_local_day(p_workspace_id, s.moment) <> public.book_local_day(p_workspace_id, s.matched_at)$old$,
  $new$-- booked on another day than the money came: that day was closed, or lay before the invoice. Under the former rule, because
         -- it waited for its approval.
         case when s.rank = 1 and case when s.dated then l.category = 'payment' and l.occurred_on <> public.book_local_day(p_workspace_id, s.moment)
                                       else public.book_local_day(p_workspace_id, s.moment) <> public.book_local_day(p_workspace_id, s.matched_at) end$new$]);

-- what the books knew when a period was closed: a dated payment was known from its entry, not from its day
select pg_temp.patch('public.invoice_receipts(uuid, date, date)', array[
  $old$join standing s on s.paid_at <= m.closed_at$old$,
  $new$join standing s on coalesce((select p.booked_at from public.invoice_match_payments p
                                                 where p.invoice_id = s.invoice_id and p.payment_ledger_id = s.payment_ledger_id), s.paid_at) <= m.closed_at$new$]);

-- the period check: a dated part pays the invoice from its day; the money leaves the account no earlier than it was put there
select pg_temp.patch('public.period_check_moves(uuid, timestamp with time zone, timestamp with time zone)', array[
  $old$p.matched_at as taken_at,$old$,
  $new$case when p.booked_at is not null then greatest(p.matched_at, (select y.created_at from money y where y.id = p.payment_ledger_id))
                else p.matched_at end as taken_at,$new$,
  $old$case when e.status = 'pending' then null else coalesce(e.decided_at, p.matched_at) end as pays_at,$old$,
  $new$case when e.status = 'pending' then null when p.booked_at is not null then p.matched_at else coalesce(e.decided_at, p.matched_at) end as pays_at,$new$,
  $old$case when u.pays_at is not null then greatest(k.created_at, u.pays_at) end as kept_at$old$,
  $new$case when exists (select 1 from public.invoice_match_payments q
                                           where q.invoice_id = u.invoice_id and q.payment_ledger_id = u.money_id and q.booked_at is not null) then u.pays_at
                             when u.pays_at is not null then greatest(k.created_at, u.pays_at) end as kept_at$new$]);

-- the statement of a day
select pg_temp.patch('public.customer_statement_items_of(uuid, uuid[], timestamp with time zone)', array[
  $old$from public.invoice_members_match_payments_at(p_workspace_id, p_member_ids, p_cutoff) p$old$,
  $new$from public.invoice_members_counted_payments_at(p_workspace_id, p_member_ids, p_cutoff) p$new$,
  $old$p.event_id is not null
             and coalesce($old$,
  $new$p.booked_at is not null as counted,
           p.event_id is not null and p.booked_at is null
             and coalesce($new$,
  $old$coalesce(sum(pt.kept_cents) filter (where not pt.waiting), 0) as kept_cents,$old$,
  $new$coalesce(sum(pt.kept_cents) filter (where not pt.waiting), 0) as kept_cents,
           bool_or(pt.counted) as counted,$new$,
  $old$             when m.id is null then d.total_cents
$old$,
  $new$             -- paid by money that came before this day and was entered or approved after it: the match did not say so yet
             when d.total_cents > 0 and p.counted and (m.id is null or m.status = 'pending')
               then greatest(d.total_cents - p.paid_cents + p.kept_cents, 0)
             when m.id is null then d.total_cents
$new$,
  $old$             when d.total_cents < 0 then 'credit_note'
$old$,
  $new$             when d.total_cents < 0 then 'credit_note'
             when p.counted and (m.id is null or m.status = 'pending') then 'partly_paid'
$new$]);
select pg_temp.patch('public.customer_statement_moves(uuid, uuid, jsonb, jsonb, timestamp with time zone, text)', array[
  $old$from public.invoice_members_match_payments_at($old$,
  $new$from public.invoice_members_counted_payments_at($new$]);
select pg_temp.patch('public.customer_statement_period_v1(uuid, uuid, date, date)', array[
  $old$      select h.at from public.invoice_match_history h
$old$,
  $new$      select p.matched_at from public.invoice_match_payments p
       where p.workspace_id = p_workspace_id and p.booked_at is not null
         and p.invoice_id in (select i.id from public.invoices i
                               where i.workspace_id = p_workspace_id and i.member_id = any (public.member_records(p_member_id)))
      union all
      select h.at from public.invoice_match_history h
$new$]);

-- undoing a part: the order is the one of the entries, the day is the one it counts on
select pg_temp.patch('public.bank_line_unmatch_part(uuid, uuid, bank_statement_lines, uuid, uuid, text, uuid)', array[
  $old$  select id into v_first from public.invoice_match_payments
   where invoice_id = v_invoice.id order by matched_at, id limit 1;$old$,
  $new$  select q.id into v_first from public.invoice_match_payments q
   where q.invoice_id = v_invoice.id order by coalesce(q.booked_at, q.matched_at), q.matched_at, q.id limit 1;$new$,
  $old$case when p.id = v_first then p.matched_at$old$,
  $new$case when p.id = v_first or p.booked_at is not null then p.matched_at$new$,
  $old$where invoice_id = v_invoice.id and id <> v_first
$old$,
  $new$where invoice_id = v_invoice.id and id <> v_first and booked_at is null
$new$,
  $old$case when v_pay.id = v_first then v_pay.matched_at$old$,
  $new$case when v_pay.id = v_first or v_pay.booked_at is not null then v_pay.matched_at$new$,
  $old$case when v_named then v_line.matched_at else$old$,
  $new$case when v_named and v_pay.booked_at is null then v_line.matched_at else$new$,
  -- a dated part of a closed month stays where it is when a later one goes: the books read each part from its own day
  $old$or (v_rest.invoice_id is not null and public.book_period_closed(p_ws,$old$,
  $new$or (v_rest.invoice_id is not null and v_rest.booked_at is null and public.book_period_closed(p_ws,$new$,
  $old$select p.invoice_id, e.actor_member_id, p.matched_at into v_next,$old$,
  $new$select p.invoice_id, e.actor_member_id, coalesce(p.booked_at, p.matched_at) into v_next,$new$,
  $old$     order by p.matched_at desc, p.id desc limit 1;$old$,
  $new$     order by coalesce(p.booked_at, p.matched_at) desc, p.id desc limit 1;$new$]);
select pg_temp.patch('public.counter_invoice_payment_reverse_v1(uuid, uuid, uuid, uuid, uuid)', array[
  $old$where p.invoice_id = v_inv.id order by p.matched_at, p.id limit 1;$old$,
  $new$where p.invoice_id = v_inv.id
   order by coalesce(p.booked_at, p.matched_at), p.matched_at, p.id limit 1;$new$,
  $old$case when p.id = v_first then p.matched_at$old$,
  $new$case when p.id = v_first or p.booked_at is not null then p.matched_at$new$,
  $old$or (v_rest.invoice_id is not null and public.book_period_closed(p_workspace_id,$old$,
  $new$or (v_rest.invoice_id is not null and v_rest.booked_at is null and public.book_period_closed(p_workspace_id,$new$]);
-- The guard of the closed books lets the match of an invoice fall back into a closed period only so: a payment of an open day goes, and
-- the match takes the day of a dated part that stays. Nothing of the closed period moves, because that part counted there already.
select pg_temp.patch('public.book_period_match_guard()', array[
  $old$     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, v_at)) then
    raise exception 'this payment is dated inside a closed period of the books: it is booked in the open period';$old$,
  $new$     and public.book_period_closed(new.workspace_id, public.book_local_day(new.workspace_id, v_at))
     and not (tg_op = 'UPDATE' and new.writeoff_at is null and old.writeoff_at is null and new.paid_cents < old.paid_cents
              and not public.book_period_closed(old.workspace_id, public.book_local_day(old.workspace_id, old.matched_at))
              and exists (select 1 from public.invoice_match_payments p
                           where p.invoice_id = new.invoice_id and p.payment_ledger_id = new.payment_ledger_id
                             and p.booked_at is not null and p.matched_at = new.matched_at)) then
    raise exception 'this payment is dated inside a closed period of the books: it is booked in the open period';$new$]);
select pg_temp.patch('public.unallocate_bank_line_v1(uuid, uuid, text, uuid)', array[
  $old$     order by p.matched_at desc, p.id desc
$old$,
  $new$     order by coalesce(p.booked_at, p.matched_at) desc, p.id desc
$new$]);
select pg_temp.patch('public.bank_line_take_back(uuid, uuid, uuid, uuid, text, uuid)', array[
  $old$select p.invoice_id, e.actor_member_id, p.matched_at into v_invoice,$old$,
  $new$select p.invoice_id, e.actor_member_id, coalesce(p.booked_at, p.matched_at) into v_invoice,$new$,
  $old$order by p.matched_at desc, p.id desc limit 1;$old$,
  $new$order by coalesce(p.booked_at, p.matched_at) desc, p.id desc limit 1;$new$]);

-- the deposit of an order: its day comes from the rule above, not from a second copy of it
select pg_temp.patch('public.order_deposit_make(uuid)', array[
  $old$  -- the VAT falls due on the day the money came in, which the return reads from the assignment; where the books of that day
  -- are closed it stays in the open period, as any payment that is assigned late
  select (v_ledger.occurred_on + time '12:00') at time zone w.timezone into v_at from public.workspaces w
   where w.id = v_o.workspace_id and v_ledger.occurred_on < public.workspace_today(w.id)
     and not public.book_period_closed(w.id, v_ledger.occurred_on);
  if v_at is not null then
    update public.invoice_match_payments set matched_at = v_at where invoice_id = v_invoice and payment_ledger_id = p_ledger_id;
    update public.invoice_matches set matched_at = v_at where invoice_id = v_invoice;
  end if;
$old$,
  $new$$new$,
  $old$  v_at timestamptz;
$old$,
  $new$$new$]);

select public.set_deskilo_schema_version(1480);
