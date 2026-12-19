-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one append-only table; one nullable column on the line, which an app of the last release ignores; one command and
--  one helper; reopen_bank_line_v1 patched at anchors, bank_statement_lines_v1 restated whole with two more keys. A
--  pair reads set aside as a transfer between own accounts, as the last release already reads it, and reopening
--  either line still answers the line it names)
--
-- #5285 (#5205 PR 1, under #5136 "What a line can become") -- the two lines of a transfer between the business's own
-- accounts close each other. 2,000.00 leaves the current account on 31 Dec and reaches the savings account on 2 Jan:
-- the debit and the credit are proposed to each other, confirmed once, and both lines are finished.
--
--   pair_bank_lines_v1(p_line_id, p_other_line_id, p_request_id) pairs a debit and a credit of two different accounts
--   of the business, of the same amount and currency, whose value days are within bank.match_window_days. Each side is
--   open (unmapped), or already set aside as 'own_transfer' with no pair. The two rows are locked in the order of
--   their ids. Both end set aside as 'own_transfer' and name each other (bank_statement_lines.paired_line_id, unique);
--   a side that was open gets its closing record, one already set aside keeps its own. The pair is recorded once
--   (bank_line_pairs). Right: the one L8 asks for each line (issueInvoices for money in, recordOutgoingPayments for
--   money out), with the gates of set_aside_bank_line_v1 (an assistant's token refused, bankImport, the bank's actor
--   check). The same request id answers the same.
--   reopen_bank_line_v1 of either side frees both: each closing record gets its reopening, with the same reason.
--   bank_statement_lines_v1 returns the line a paired line names ('paired_line') and, for the person who may decide
--   both sides, the lines of the business's other accounts that fit ('pair_candidates'): the bank's transfers first,
--   then the nearest value day. A side that has not arrived yet leaves its line open: nothing is proposed.
--
-- A transfer changes no posting: a pair writes no ledger entry and no posting, as setting a line aside writes none.
--
-- Refusals of the new command: 42501 (a stranger, a member without the right of either side, an assistant's token),
-- DKN01 (an unknown line, or one of another business), 0A000 (bankImport off), DKB02 (no request id, a line to review
-- first, a duplicate, two lines of one account or of no account, two movements of one direction, another amount or
-- currency, value days further apart than the window), DKG30 (a request id used for another pair), DKB01 (a line no
-- longer open or already paired).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the record of a pair ────────────────────────────────────────────────────
create table public.bank_line_pairs (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  debit_line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  credit_line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check (debit_line_id <> credit_line_id),
  constraint bank_line_pairs_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_pairs');
select public.ensure_table_guards('public.bank_line_pairs', array['viewFinances', 'issueInvoices'], null);
create index bank_line_pairs_debit on public.bank_line_pairs (debit_line_id);
create index bank_line_pairs_credit on public.bank_line_pairs (credit_line_id);

-- ── the line: the other side of its transfer ────────────────────────────────
-- audience: all row readers (the line of another own account a transfer joins it to, read by whoever reads the line)
alter table public.bank_statement_lines
  add column paired_line_id uuid references public.bank_statement_lines(id) on delete set null;
alter table public.bank_statement_lines
  add constraint bank_statement_lines_paired
    check (paired_line_id is null or (state = 'set_aside' and paired_line_id <> id));
-- A line is the other side of one transfer at most.
create unique index bank_statement_lines_paired_once
  on public.bank_statement_lines (paired_line_id) where paired_line_id is not null;

-- ── which side may be paired ────────────────────────────────────────────────
-- A line of an account, with no pair: open and carrying nothing, or set aside as a transfer between own accounts.
create or replace function public.bank_line_pairable(l public.bank_statement_lines)
returns boolean language sql stable set search_path = public as $fn$
  select l.bank_account_id is not null and l.paired_line_id is null
     and ((l.state = 'open' and public.bank_line_status(l) = 'open' and public.bank_line_is_unmapped(l))
          or (l.state = 'set_aside' and exists (select 1 from public.bank_line_closures c
                                                where c.id = l.closure_id and c.kind = 'own_transfer')));
$fn$;
revoke execute on function public.bank_line_pairable(public.bank_statement_lines) from public, anon, authenticated;

-- ── the pair ────────────────────────────────────────────────────────────────
create or replace function public.pair_bank_lines_v1(p_line_id uuid, p_other_line_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_amount bigint;
  v_other_ws uuid;
  v_other_amount bigint;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_other public.bank_statement_lines;
  v_side public.bank_statement_lines;
  v_done public.bank_line_pairs;
  v_window int;
  v_closure uuid;
  v_pair uuid;
begin
  -- Authorised first, locked after. Each side asks the right of its direction: money in is the biller's, money out the
  -- payer's. A line of another business reads as an unknown one.
  select workspace_id, amount_cents into v_ws, v_amount from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, case when v_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  select workspace_id, amount_cents into v_other_ws, v_other_amount
    from public.bank_statement_lines where id = p_other_line_id;
  if v_other_ws is distinct from v_ws then
    raise exception 'you may not do this for the bank statements' using errcode = 'DKN01';
  end if;
  perform public.bank_import_actor(v_ws,
    case when v_other_amount > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The two rows are locked in the order of their ids: two pairings of crossed lines wait, they never deadlock.
  perform 1 from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  select * into v_other from public.bank_statement_lines where id = p_other_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_pairs where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if least(v_done.debit_line_id, v_done.credit_line_id) <> least(p_line_id, p_other_line_id)
       or greatest(v_done.debit_line_id, v_done.credit_line_id) <> greatest(p_line_id, p_other_line_id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_done.id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' or v_other.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' or v_other.state = 'duplicate' then
    raise exception 'a duplicate movement is already decided' using errcode = 'DKB02';
  end if;
  if v_line.bank_account_id is null or v_other.bank_account_id is null
     or v_line.bank_account_id = v_other.bank_account_id then
    raise exception 'a transfer between own accounts joins two different accounts' using errcode = 'DKB02';
  end if;
  if (v_line.amount_cents > 0) = (v_other.amount_cents > 0) then
    raise exception 'a transfer leaves one account and reaches the other' using errcode = 'DKB02';
  end if;
  if v_line.currency <> v_other.currency or v_line.amount_cents <> -v_other.amount_cents then
    raise exception 'the two movements differ in amount or currency' using errcode = 'DKB02';
  end if;
  v_window := (public.setting_value(v_ws, 'bank.match_window_days') #>> '{}')::int;
  if abs(v_line.value_date - v_other.value_date) > v_window then
    raise exception 'the two movements are further apart than the matching window' using errcode = 'DKB02';
  end if;
  if not public.bank_line_pairable(v_line) or not public.bank_line_pairable(v_other) then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_pairs (workspace_id, debit_line_id, credit_line_id, request_id, actor_member_id)
  values (v_ws,
          case when v_line.amount_cents < 0 then p_line_id else p_other_line_id end,
          case when v_line.amount_cents < 0 then p_other_line_id else p_line_id end,
          p_request_id, v_me)
  returning id into v_pair;
  -- Each side ends set aside as a transfer between own accounts and names the other. A side that was open gets its
  -- closing record; one already set aside so keeps its own. Nothing is posted: a transfer moves no balance of the
  -- business.
  for v_side in select * from public.bank_statement_lines where id in (p_line_id, p_other_line_id) order by id loop
    v_closure := v_side.closure_id;
    if v_side.state = 'open' then
      insert into public.bank_line_closures (workspace_id, line_id, ending, kind, note, request_id, actor_member_id)
      values (v_ws, v_side.id, 'set_aside', 'own_transfer', '', gen_random_uuid(), v_me)
      returning id into v_closure;
    end if;
    update public.bank_statement_lines
       set state = 'set_aside', closure_id = v_closure,
           paired_line_id = case when v_side.id = p_line_id then p_other_line_id else p_line_id end
     where id = v_side.id;
  end loop;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'paired_line_id', p_other_line_id, 'pair_id', v_pair,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.pair_bank_lines_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.pair_bank_lines_v1(uuid, uuid, uuid) to authenticated;

-- ── reopening either side frees both ────────────────────────────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.reopen_bank_line_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_id uuid;
$o$,
    $n$  v_id uuid;
  v_other public.bank_statement_lines;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
$o$,
    $n$  -- #5285: a line paired with another is locked with it, in the order of their ids.
  perform 1 from public.bank_statement_lines
   where id in (p_line_id, (select x.paired_line_id from public.bank_statement_lines x where x.id = p_line_id))
   order by id for update;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null
   where id = p_line_id
  returning * into v_line;
$o$,
    $n$  -- #5285: the other side of a transfer between own accounts is freed too, by the right of its direction.
  if v_line.paired_line_id is not null then
    select * into v_other from public.bank_statement_lines where id = v_line.paired_line_id;
    perform public.bank_import_actor(v_ws,
      case when v_other.amount_cents > 0 then 'issueInvoices' else 'recordOutgoingPayments' end);
  end if;
  update public.bank_statement_lines
     set state = 'open', payout_id = null, closure_id = null, paired_line_id = null
   where id = p_line_id
  returning * into v_line;
  if v_other.id is not null then
    insert into public.bank_line_reopenings (workspace_id, line_id, closure_id, reason, request_id, actor_member_id)
    values (v_ws, v_other.id, v_other.closure_id, v_reason, gen_random_uuid(), v_me);
    update public.bank_statement_lines
       set state = 'open', closure_id = null, paired_line_id = null
     where id = v_other.id;
  end if;
$n$);
  if v_def is null then raise exception 'reopen_bank_line_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.reopen_bank_line_v1(uuid, text, uuid) from public, anon;
grant execute on function public.reopen_bank_line_v1(uuid, text, uuid) to authenticated;

-- ── the lines: the other side of a pair, and the lines that could be ────────
-- restates 1207: 26 of 243 lines change (the patches of 1208 and 1210 carried, and the paired line and its candidates)
CREATE OR REPLACE FUNCTION public.bank_statement_lines_v1(p_statement_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_sees_payments boolean;
  v_pays_bills boolean;
  v_takes_payouts boolean;
  v_reads_bills boolean;
  v_ws uuid;
begin
  select s.workspace_id into v_ws from public.bank_statements s where s.id = p_statement_id;
  -- An unknown statement reads as one the caller may not read: the guard turns
  -- a null space away with 42501, so a uuid tells nobody whether it exists.
  perform public.bank_import_actor(v_ws, 'read');
  -- The payments reported as made are read by those who read them
  -- anywhere (outgoing_payments_select): the finances or their recorder.
  v_sees_payments := public.is_owner_of(v_ws)
    or public.has_permission(v_ws, 'viewFinances')
    or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L5: the bills a movement out could pay, for the person who may pay them.
  v_pays_bills := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'recordOutgoingPayments');
  -- #5136 L6: the payouts money in could be the arrival of, for the person who may say so.
  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
  -- #5201: the bill recorded from a debit, for who reads the payments, pays bills or manages purchases.
  v_reads_bills := v_sees_payments or v_pays_bills or public.has_permission(v_ws, 'managePurchases');
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
      'kind', l.kind,
      'status', public.bank_line_status(l),
      'resembles_line_id', l.resembles_line_id,
      'invoice_id', l.invoice_id,
      'invoice_number', (select i.number from public.invoices i where i.id = l.invoice_id),
      -- #5136 L3: whose payment a line that names no invoice is.
      'payment_member_id', case when l.invoice_id is null then
          (select c.member_id from public.bank_line_customer_payments c
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      'payment_member_name', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select coalesce(nullif(m.managed_name, ''),
                           (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), '')
             from public.bank_line_customer_payments c join public.members m on m.id = c.member_id
            where c.line_id = l.id and c.payment_ledger_id = l.payment_ledger_id) end,
      -- #5136 L5: whether the payment a movement out reconciles pays a supplier's bill.
      -- #5136 L8: the kind and the note of a line set aside.
      'set_aside', case when l.state = 'set_aside' then
          (select jsonb_build_object('kind', c.kind, 'note', c.note)
             from public.bank_line_closures c where c.id = l.closure_id) end,
      -- #5136 L6: the payout whose arrival the line is.
      'payout', case when l.payout_id is not null then
          (select jsonb_build_object('id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
             from public.provider_payouts p where p.id = l.payout_id) end,
      -- #5136 L6: the payouts of the line's currency and amount that arrived by no line yet, nearest day first.
      'payout_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'provider', p.provider, 'reference', p.payout_id,
                     'amount_cents', p.amount_cents, 'arrival_date', p.arrival_date)
                     order by abs(coalesce(p.arrival_date, l.value_date) - l.value_date), p.payout_id)
             from public.provider_payouts p
            where p.workspace_id = l.workspace_id and p.currency = l.currency
              and p.amount_cents = l.amount_cents and p.status not in ('failed', 'canceled')
              and not exists (select 1 from public.bank_statement_lines o where o.payout_id = p.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- BK1 (#5213): the declared payment a line is attached to.
      'declared_payment', case when l.invoice_id is null and l.payment_ledger_id is not null then
          (select jsonb_build_object(
                    'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                    'payer', coalesce(nullif(m.managed_name, ''),
                                      (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
                    'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                    'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                   from public.invoice_match_payments imp
                                                   join public.invoices i on i.id = imp.invoice_id
                                                  where imp.payment_ledger_id = le.id), '[]'::jsonb))
             from public.bank_line_links k
             join public.ledger_entries le on le.id = k.payment_ledger_id
             join public.members m on m.id = le.member_id
            where k.line_id = l.id and k.kind = 'declared' and k.payment_ledger_id = l.payment_ledger_id
              and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) end,
      -- BK1 (#5213): the payments customers declared and the business confirmed, of the line's amount in the
      -- business's currency, that no line holds and that were not moved, nearest day first; for the person who may
      -- attach them.
      'declared_candidates', case
        when l.amount_cents > 0 and l.state = 'open' and l.payment_ledger_id is null and v_takes_payouts
             and l.currency = (select upper(w.currency_code) from public.workspaces w where w.id = l.workspace_id) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', le.id, 'member_id', le.member_id, 'amount_cents', le.amount_cents,
                     'payer', coalesce(nullif(m.managed_name, ''),
                                       (select public.profile_full_name(pr) from public.profiles pr where pr.id = m.user_id), ''),
                     'paid_on', coalesce(le.occurred_on, public.book_local_day(le.workspace_id, le.created_at)),
                     'invoice_numbers', coalesce((select jsonb_agg(i.number order by i.issued_at nulls last, i.number)
                                                    from public.invoice_match_payments imp
                                                    join public.invoices i on i.id = imp.invoice_id
                                                   where imp.payment_ledger_id = le.id), '[]'::jsonb))
                     order by abs(coalesce(le.occurred_on, l.value_date) - l.value_date), le.id)
             from public.ledger_entries le
             join public.members m on m.id = le.member_id
            where le.workspace_id = l.workspace_id and le.kind = 'credit' and le.category = 'payment'
              and le.event_id is not null and le.amount_cents = l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = le.id)
              and not exists (select 1 from public.ledger_credit_moves mv
                               where mv.from_credit_id = le.id or mv.reversal_ledger_id = le.id)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- BK1 (#5204): the credit notes refunded for the amount of a movement out still open, in its currency, that no
      -- movement paid back yet, nearest day first; for the person who may reconcile it.
      'refund_candidates', case
        when l.amount_cents < 0 and l.state = 'open' and l.outgoing_payment_id is null and l.invoice_id is null
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', i.id, 'number', i.number, 'customer', i.member_name, 'amount_cents', x.paid_cents,
                     'refunded_on', public.book_local_day(i.workspace_id, x.matched_at))
                     order by abs(public.book_local_day(i.workspace_id, x.matched_at) - l.value_date), i.number)
             from public.invoices i
             join public.invoice_matches x on x.invoice_id = i.id
            where i.workspace_id = l.workspace_id and i.total_cents < 0 and i.voided_at is null
              and i.currency = l.currency and x.resolution = 'refunded' and x.status = 'confirmed'
              and x.paid_cents = -l.amount_cents
              and not exists (select 1 from public.bank_statement_lines o
                               where o.invoice_id = i.id and o.amount_cents < 0)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5202: what is left of a movement out, and the payments it carries, first one first.
      'remaining_cents', case when l.amount_cents < 0 and (v_sees_payments or v_pays_bills)
                              then public.bank_line_left_cents(l) end,
      'payments', case when l.amount_cents < 0 and l.outgoing_payment_id is not null and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''),
                     'bill_payment', exists (
                        select 1 from public.purchase_settlement_allocations a
                          join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
                         where a.workspace_id = l.workspace_id and a.payment_id = p.id
                           and a.kind = 'payment' and o.creditor_kind = 'supplier'
                           and not exists (select 1 from public.purchase_settlement_allocations r
                                            where r.original_allocation_id = a.id)))
                     order by x.rank, x.at, p.id)
             from (select l.outgoing_payment_id as payment_id, 0 as rank, l.matched_at as at
                   union all
                   select b.outgoing_payment_id, 1, b.created_datetime
                     from public.bank_line_payments b where b.line_id = l.id) x
             join public.outgoing_payments p on p.id = x.payment_id), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5201: the live bill recorded from a movement out, its state, and its payable once approved.
      'line_bill', case when l.amount_cents < 0 and v_reads_bills then
          (select jsonb_build_object('purchase_id', pd.id, 'state', pd.state, 'reference', pd.original_reference,
                    'obligation_id', (select o.id from public.purchase_obligations o
                                       where o.workspace_id = pd.workspace_id and o.purchase_id = pd.id
                                         and o.creditor_kind = 'supplier'))
             from public.purchase_documents pd
            where pd.workspace_id = l.workspace_id and pd.source_bank_line_id = l.id
              and pd.state not in ('rejected', 'cancelled')) end,
      -- #5285: the line of another own account a transfer joins this one to.
      'paired_line', case when l.paired_line_id is not null then
          (select jsonb_build_object('id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                    'amount_cents', o.amount_cents,
                    'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                        o.account))
             from public.bank_statement_lines o where o.id = l.paired_line_id) end,
      -- #5285: the lines of the business's other accounts that could be the other side of a transfer: the opposite
      -- amount in the same currency, value days within the matching window, the bank's transfers first, the nearest
      -- day next; for the person who may decide both sides.
      'pair_candidates', case
        when v_takes_payouts and v_pays_bills and public.bank_line_pairable(l) then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', o.id, 'statement_id', o.statement_id, 'value_date', o.value_date,
                     'amount_cents', o.amount_cents, 'counterparty_name', o.counterparty_name, 'kind', o.kind,
                     'account', coalesce((select a.name from public.bank_accounts a where a.id = o.bank_account_id),
                                         o.account))
                     order by (o.kind in ('transfer', 'instantTransfer')) is not true,
                              abs(o.value_date - l.value_date), o.id)
             from public.bank_statement_lines o
            where o.workspace_id = l.workspace_id and o.bank_account_id <> l.bank_account_id
              and o.amount_cents = -l.amount_cents and o.currency = l.currency
              and abs(o.value_date - l.value_date)
                  <= (public.setting_value(l.workspace_id, 'bank.match_window_days') #>> '{}')::int
              and public.bank_line_pairable(o)), '[]'::jsonb)
        else '[]'::jsonb end,
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.amount_cents = public.bank_line_left_cents(l) desc, p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported'
                      and p.currency = l.currency and p.amount_cents <= public.bank_line_left_cents(l)), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = public.bank_line_left_cents(l) desc, b.due_on nulls last, b.id)
             from (select o.id, o.revision, o.due_on, o.amount_cents,
                          coalesce(su.name, '') as supplier,
                          coalesce(pd.original_reference, '') as reference,
                          o.amount_cents - coalesce((select sum(a.amount_cents)
                                                       from public.purchase_settlement_allocations a
                                                      where a.workspace_id = o.workspace_id
                                                        and a.obligation_id = o.id), 0) as remaining_cents,
                          coalesce((select br.iban <> '' and br.iban = l.counterparty_iban
                                      from public.supplier_bank_revisions br
                                     where br.supplier_id = su.id and br.revision = su.bank_revision), false)
                            as iban_matches
                     from public.purchase_obligations o
                     join public.suppliers su on su.workspace_id = o.workspace_id and su.id = o.creditor_supplier_id
                     left join public.purchase_documents pd on pd.workspace_id = o.workspace_id and pd.id = o.purchase_id
                    where o.workspace_id = l.workspace_id and o.creditor_kind = 'supplier'
                      and o.state = 'open' and o.currency = l.currency) b
            where b.remaining_cents > 0), '[]'::jsonb)
        else '[]'::jsonb end)
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1217);
