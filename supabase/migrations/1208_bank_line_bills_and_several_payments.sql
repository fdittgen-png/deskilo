-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (one table; one column on purchase_documents with its partial unique index; two helpers and one reader;
--  bank_line_status, bank_line_out_facts, reconcile_bank_line_out_v1 and pay_bill_from_bank_line_v1 restated whole
--  with their parameters unchanged; outgoing_payments_guard patched at anchors; unreconcile_bank_line_out_v1 keeps
--  its three parameters and gains a four-parameter overload naming the payment; reverse_bank_line_bill_payment_v1
--  gains a fourth parameter, defaulted, naming the payment;
--  save_purchase_draft_v1, bank_statement_lines_v1, set_aside_bank_line_v1, link_bank_line_payout_v1 and
--  reconcile_bank_line_refund_v1 patched at anchors; no new line state. An app of the last
--  release reads a partly mapped movement out as open money out, and is refused by the server for any payment larger
--  than what is left of it; it reads the new keys of a line not at all.)
--
-- #5201 -- a bank debit with no candidate becomes a supplier's bill. The bill dialog is opened from the debit with
-- its amount, day, text and supplier proposed; the draft names the line it is recorded from
-- (purchase_documents.source_bank_line_id, written by save_purchase_draft_v1 from the payload key
-- 'source_bank_line_id' on a new bill only). A line is named by one bill at a time: a second bill from the same line
-- is refused, and a bill rejected or cancelled frees it through the partial unique index; the purchase keeps its own
-- history, so there is no release command. The line says which bill waits for it and in which state
-- (bank_statement_lines_v1 'line_bill'); approved, the app opens L5 (pay_bill_from_bank_line_v1, unchanged in what it
-- does) with that bill chosen. The purchase reads the line it came from and the lines that paid it
-- (purchase_bank_lines_v1), for who reads the bank statements.
--
-- #5202 -- one debit pays several bills. A movement out keeps naming its first payment in
-- bank_statement_lines.outgoing_payment_id, exactly as before (305, 331 and 335 read that column: the one-payment
-- case reads as it did), and carries every further payment in bank_line_payments (one row per payment out, a payment
-- on one line at most). What is left of a line is its amount less its payments (bank_line_left_cents);
-- bank_line_status answers 'reconciled' when nothing is left and the line's own state otherwise, so no new status
-- exists. reconcile_bank_line_out_v1 and pay_bill_from_bank_line_v1 take a payment up to what is left (a bill is paid
-- for the least of what remains of it and what is left of the line); the reader offers the payments up to what is
-- left and every open bill with something to pay, and returns what is left and the payments the line carries. The
-- undo names the payment it unlinks (the four-parameter overloads); without one it works only on a line that carries a
-- single payment. When the first payment is unlinked, the next one takes its place in the column. bank_line_out_facts
-- and outgoing_payments_guard read both places.
--
-- A partly paid movement reads open: set aside (L8), a payout's arrival (L6) and a refund (#5204) refuse a line that
-- carries any payment out (bank_line_is_unmapped). The payments a line carries are read by who reads the payments
-- made, its bill by who reads the payments, pays bills or manages purchases.
--
-- Refusals: save_purchase_draft_v1 refuses a source line from who neither reads the bank statements nor records
-- payments out (42501), a line that is not an open debit of the space with something left, and a
-- line another live bill names (DKB01); reconcile_bank_line_out_v1 refuses a payment larger than what is left
-- (DKB02) and a line with nothing left (DKB01); the undo refuses a payment the line does not carry and, without a
-- payment named, a line that carries several (DKB02).

create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── the payments of a line beyond its first ────────────────────────────────
create table public.bank_line_payments (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  outgoing_payment_id uuid not null,
  amount_cents bigint not null check (amount_cents > 0),
  actor_member_id uuid not null,
  foreign key (workspace_id, outgoing_payment_id) references public.outgoing_payments (workspace_id, id),
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_payments_payment unique (outgoing_payment_id)
);
select public.ensure_system_columns('bank_line_payments');
-- Read by who reads the payments made (as outgoing_payments_select): the finances or their recorder.
select public.ensure_table_guards('public.bank_line_payments', array['viewFinances', 'recordOutgoingPayments'], null);
create index bank_line_payments_line on public.bank_line_payments (line_id);

-- ── #5201: the debit a bill is recorded from ────────────────────────────────
-- audience: all row readers
alter table public.purchase_documents
  add column source_bank_line_id uuid references public.bank_statement_lines(id);
create unique index purchase_documents_source_bank_line on public.purchase_documents (source_bank_line_id)
  where source_bank_line_id is not null and state not in ('rejected', 'cancelled');

-- ── what is left of a movement out ──────────────────────────────────────────
create or replace function public.bank_line_left_cents(l public.bank_statement_lines)
returns bigint language sql stable security definer set search_path = public as $fn$
  select case when l.amount_cents >= 0 then 0::bigint else
    -l.amount_cents::bigint
      - coalesce((select p.amount_cents from public.outgoing_payments p where p.id = l.outgoing_payment_id), 0)
      - coalesce((select sum(b.amount_cents) from public.bank_line_payments b where b.line_id = l.id), 0) end;
$fn$;
revoke execute on function public.bank_line_left_cents(public.bank_statement_lines) from public, anon, authenticated;

-- Whether the movement [p_line] carries the payment out [p_payment], first or further.
create or replace function public.bank_line_carries(p_line uuid, p_payment uuid)
returns boolean language sql stable security definer set search_path = public as $fn$
  select exists (select 1 from public.bank_statement_lines l where l.id = p_line and l.outgoing_payment_id = p_payment)
      or exists (select 1 from public.bank_line_payments b where b.line_id = p_line and b.outgoing_payment_id = p_payment);
$fn$;
revoke execute on function public.bank_line_carries(uuid, uuid) from public, anon, authenticated;

-- Whether the movement [l] carries no payment out at all: the other ends of a line take only such a one.
create or replace function public.bank_line_is_unmapped(l public.bank_statement_lines)
returns boolean language sql stable security definer set search_path = public as $fn$
  select l.outgoing_payment_id is null
     and not exists (select 1 from public.bank_line_payments b where b.line_id = l.id);
$fn$;
revoke execute on function public.bank_line_is_unmapped(public.bank_statement_lines) from public, anon, authenticated;

-- ── where a line stands ─────────────────────────────────────────────────────
-- restates 1207: a line with a payment reads reconciled only once nothing is left of it.
create or replace function public.bank_line_status(l public.bank_statement_lines)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when l.outgoing_payment_id is not null then
      case when public.bank_line_left_cents(l) > 0 then l.state else 'reconciled' end
    -- BK1 (#5204): money out that paid back a refunded credit note names it.
    when l.amount_cents < 0 and l.invoice_id is not null then 'reconciled'
    when l.payment_ledger_id is not null then coalesce(
      (select case when bool_or(e.status = 'pending') then 'pending'
                   when sum(imp.amount_cents) >= max(le.amount_cents) then 'matched'
                   else 'recorded' end
         from public.invoice_match_payments imp
         join public.ledger_entries le on le.id = imp.payment_ledger_id
         left join public.events e on e.id = imp.event_id
        where imp.payment_ledger_id = l.payment_ledger_id
       having count(*) > 0), 'recorded')
    else l.state end;
$fn$;
-- Read inside the definer functions only.
revoke execute on function public.bank_line_status(public.bank_statement_lines) from public, anon, authenticated;

-- ── the bank's facts of a payment out, from either place ────────────────────
-- restates 0642: a payment carried as a further payment of a line reads that line too.
create or replace function public.bank_line_out_facts(p_workspace_id uuid, p_payment_id uuid)
returns jsonb language sql stable set search_path = public as $fn$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and l.outgoing_payment_id is not null
       and l.outgoing_payment_id = p_payment_id
    union all
    select l.value_date, l.reference
      from public.bank_line_payments b
      join public.bank_statement_lines l on l.id = b.line_id
     where b.workspace_id = p_workspace_id
       and b.outgoing_payment_id = p_payment_id
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$fn$;
revoke execute on function public.bank_line_out_facts(uuid, uuid) from public, anon;
grant execute on function public.bank_line_out_facts(uuid, uuid) to authenticated;

-- ── a payment out is reconciled by a line carrying it, first or further ────
do $patch$
declare
  v_def text := pg_get_functiondef('public.outgoing_payments_guard()'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$              and exists (select 1 from public.bank_statement_lines b
                           where b.outgoing_payment_id = new.id))
$o$,
    $n$              and (exists (select 1 from public.bank_statement_lines b
                            where b.outgoing_payment_id = new.id)
                   or exists (select 1 from public.bank_line_payments p
                               where p.outgoing_payment_id = new.id)))
$n$);
  if v_def is null then raise exception 'outgoing_payments_guard: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$              and not exists (select 1 from public.bank_statement_lines b
                               where b.outgoing_payment_id = new.id)
$o$,
    $n$              and not exists (select 1 from public.bank_statement_lines b
                               where b.outgoing_payment_id = new.id)
              and not exists (select 1 from public.bank_line_payments p
                               where p.outgoing_payment_id = new.id)
$n$);
  if v_def is null then raise exception 'outgoing_payments_guard: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.outgoing_payments_guard() from public, anon, authenticated;

-- ── a payment up to what is left ────────────────────────────────────────────
-- restates 0603: a payment of at most what is left; the first one in the column, every further one in the table.
create or replace function public.reconcile_bank_line_out_v1(p_line_id uuid, p_outgoing_payment_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_line public.bank_statement_lines;
  v_pay public.outgoing_payments;
  v_me uuid;
  v_left bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  -- The guard turns a null space away (42501).
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if v_line.state <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in reconciles no payment out' using errcode = 'DKB02';
  end if;
  v_left := public.bank_line_left_cents(v_line);
  if v_line.invoice_id is not null or v_left <= 0 then
    raise exception 'this movement already reconciles a payment' using errcode = 'DKB01';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = p_outgoing_payment_id and workspace_id = v_line.workspace_id for update;
  if v_pay.id is null then
    raise exception 'unknown outgoing payment' using errcode = 'DKB02';
  end if;
  if v_pay.state <> 'reported' then
    raise exception 'only a payment reported as made is reconciled' using errcode = 'DKB02';
  end if;
  -- #5202: a payment of at most what is left of the movement.
  if v_pay.currency <> v_line.currency or v_pay.amount_cents > v_left then
    raise exception 'the payment and the movement differ in amount or currency' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    update public.bank_statement_lines
       set outgoing_payment_id = v_pay.id, matched_by_member_id = v_me, matched_at = now()
     where id = p_line_id
    returning * into v_line;
  else
    insert into public.bank_line_payments (workspace_id, line_id, outgoing_payment_id, amount_cents, actor_member_id)
    values (v_ws, v_line.id, v_pay.id, v_pay.amount_cents, v_me);
  end if;
  update public.outgoing_payments
     set state = 'reconciled', booking_date = v_line.booking_date, value_date = v_line.value_date
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'remaining_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.reconcile_bank_line_out_v1(uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_out_v1(uuid, uuid) to authenticated;

-- ── the undo names the payment it unlinks ───────────────────────────────────
-- The four-parameter undo is the live three-parameter one, patched: it names the payment it unlinks.
do $patch$
declare
  v_def text := pg_get_functiondef('public.unreconcile_bank_line_out_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$(p_line_id uuid, p_reason text, p_request_id uuid)
$o$,
    $n$(p_line_id uuid, p_reason text, p_request_id uuid, p_outgoing_payment_id uuid)
$n$);
  if v_def is null then raise exception 'unreconcile_bank_line_out_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_id uuid;
begin
$o$,
    $n$  v_id uuid;
  v_further public.bank_line_payments;
  v_next public.bank_line_payments;
  v_target uuid;
begin
$n$);
  if v_def is null then raise exception 'unreconcile_bank_line_out_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'unreconciliation_id', v_done.id, 'status', 'open');
$o$,
    $n$      'unreconciliation_id', v_done.id, 'status', public.bank_line_status(v_line));
$n$);
  if v_def is null then raise exception 'unreconcile_bank_line_out_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = v_line.outgoing_payment_id and workspace_id = v_ws for update;
  if v_pay.state <> 'reconciled' then
    raise exception 'the payment this movement names is not reconciled' using errcode = 'DKB01';
  end if;

  insert into public.bank_line_unreconciliations
    (workspace_id, line_id, outgoing_payment_id, reconciled_by_member_id, reconciled_at,
     booking_date, value_date, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_pay.id, v_line.matched_by_member_id, v_line.matched_at,
          v_pay.booking_date, v_pay.value_date, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_id;
  update public.bank_statement_lines
     set outgoing_payment_id = null, matched_by_member_id = null, matched_at = null
   where id = v_line.id
  returning * into v_line;
  update public.outgoing_payments
     set state = 'reported', booking_date = null, value_date = null
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'unreconciliation_id', v_id, 'status', public.bank_line_status(v_line));
$o$,
    $n$  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  -- #5202: the payment to unlink; none named is the line's only one.
  if p_outgoing_payment_id is null then
    if exists (select 1 from public.bank_line_payments b where b.line_id = v_line.id) then
      raise exception 'this movement carries several payments: name the one to unlink' using errcode = 'DKB02';
    end if;
    v_target := v_line.outgoing_payment_id;
  elsif public.bank_line_carries(v_line.id, p_outgoing_payment_id) then
    v_target := p_outgoing_payment_id;
  else
    raise exception 'this movement does not carry that payment' using errcode = 'DKB02';
  end if;
  select * into v_pay from public.outgoing_payments
   where id = v_target and workspace_id = v_ws for update;
  if v_pay.state <> 'reconciled' then
    raise exception 'the payment this movement names is not reconciled' using errcode = 'DKB01';
  end if;
  select * into v_further from public.bank_line_payments
   where line_id = v_line.id and outgoing_payment_id = v_target;

  insert into public.bank_line_unreconciliations
    (workspace_id, line_id, outgoing_payment_id, reconciled_by_member_id, reconciled_at,
     booking_date, value_date, reason, request_id, actor_member_id)
  values (v_ws, v_line.id, v_pay.id,
          case when v_further.id is null then v_line.matched_by_member_id else v_further.actor_member_id end,
          case when v_further.id is null then v_line.matched_at else v_further.created_datetime end,
          v_pay.booking_date, v_pay.value_date, left(btrim(p_reason), 300), p_request_id, v_me)
  returning id into v_id;
  if v_further.id is not null then
    delete from public.bank_line_payments where id = v_further.id;
  else
    -- The first payment let go: the next one, if any, takes its place.
    select * into v_next from public.bank_line_payments
     where line_id = v_line.id order by created_datetime, id limit 1;
    if v_next.id is not null then
      delete from public.bank_line_payments where id = v_next.id;
    end if;
    update public.bank_statement_lines
       set outgoing_payment_id = v_next.outgoing_payment_id, matched_by_member_id = v_next.actor_member_id,
           matched_at = v_next.created_datetime
     where id = v_line.id;
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  update public.outgoing_payments
     set state = 'reported', booking_date = null, value_date = null
   where id = v_pay.id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_pay.id,
    'unreconciliation_id', v_id, 'remaining_cents', public.bank_line_left_cents(v_line),
    'status', public.bank_line_status(v_line));
$n$);
  if v_def is null then raise exception 'unreconcile_bank_line_out_v1: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.unreconcile_bank_line_out_v1(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.unreconcile_bank_line_out_v1(uuid, text, uuid, uuid) to authenticated;

-- The three-parameter call of the last release: the line's only payment.
-- restates 0645
create or replace function public.unreconcile_bank_line_out_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language sql security invoker set search_path = public as $fn$
  select public.unreconcile_bank_line_out_v1(p_line_id, p_reason, p_request_id, null::uuid);
$fn$;
revoke execute on function public.unreconcile_bank_line_out_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unreconcile_bank_line_out_v1(uuid, text, uuid) to authenticated;

-- ── L5: a bill paid for what is left of the line, or what remains of the bill ─
-- restates 1202: the least of what is left of the movement and what remains of the bill.
create or replace function public.pay_bill_from_bank_line_v1(
  p_line_id uuid, p_obligation_id uuid, p_revision int, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.outgoing_payments;
  v_ob public.purchase_obligations;
  v_paid jsonb;
  v_payment uuid;
  v_left bigint;
  v_remaining bigint;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered: the payment it reported is one the line carries.
  select * into v_done from public.outgoing_payments
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if not public.bank_line_carries(v_line.id, v_done.id) then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_done.id, 'replayed', true,
      'remaining_cents', public.bank_line_left_cents(v_line), 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays no bill' using errcode = 'DKB02';
  end if;
  v_left := public.bank_line_left_cents(v_line);
  if v_line.invoice_id is not null or v_left <= 0 then
    raise exception 'this movement already reconciles a payment' using errcode = 'DKB01';
  end if;
  select * into v_ob from public.purchase_obligations
   where id = p_obligation_id and workspace_id = v_ws;
  if v_ob.id is null or v_ob.creditor_kind <> 'supplier' then
    raise exception 'unknown bill' using errcode = 'DKB02';
  end if;
  if v_ob.currency <> v_line.currency then
    raise exception 'the bill is in another currency than the movement' using errcode = 'DKB02';
  end if;
  -- #5202: a bill smaller than what is left is paid exactly; a larger one for what is left.
  v_remaining := v_ob.amount_cents - coalesce((select sum(a.amount_cents) from public.purchase_settlement_allocations a
                                                where a.workspace_id = v_ws and a.obligation_id = v_ob.id), 0);
  if v_remaining <= 0 then
    raise exception 'nothing remains to pay of this bill' using errcode = 'DKB02';
  end if;
  -- Reported and reconciled in one act: the payment's request id, the bank's value day as the day paid.
  v_paid := public.record_supplier_payment_v1(v_ws, p_obligation_id, least(v_left, v_remaining)::int, p_revision,
    p_request_id, v_line.value_date, 'bank_transfer',
    left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                  nullif(v_line.remittance, ''), v_line.transaction_id), 200));
  v_payment := (v_paid ->> 'payment_id')::uuid;
  perform public.reconcile_bank_line_out_v1(p_line_id, v_payment);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', v_line.id, 'outgoing_payment_id', v_payment, 'replayed', false,
    'obligation', v_paid -> 'obligation', 'remaining_cents', public.bank_line_left_cents(v_line),
    'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, int, uuid) from public, anon;
grant execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, int, uuid) to authenticated;

-- ── L5 undo, the bill too, of the payment named ─────────────────────────────
-- restates 1202: the payment named, or the line's only one (none named: the call of the last release).
drop function if exists public.reverse_bank_line_bill_payment_v1(uuid, text, uuid);
create function public.reverse_bank_line_bill_payment_v1(
  p_line_id uuid, p_reason text, p_request_id uuid, p_outgoing_payment_id uuid default null)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_unreconciliations;
  v_alloc public.purchase_settlement_allocations;
  v_ob public.purchase_obligations;
  v_target uuid;
  v_unlinked jsonb;
  v_reversed jsonb;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unreconciliations
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_done.outgoing_payment_id,
      'unreconciliation_id', v_done.id, 'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if btrim(coalesce(p_reason, '')) = '' then
    raise exception 'state why the payment is undone' using errcode = 'DKB02';
  end if;
  if v_line.outgoing_payment_id is null then
    raise exception 'this movement reconciles no payment' using errcode = 'DKB01';
  end if;
  -- #5202: the payment named, or the line's only one.
  if p_outgoing_payment_id is null then
    if exists (select 1 from public.bank_line_payments b where b.line_id = v_line.id) then
      raise exception 'this movement carries several payments: name the one to undo' using errcode = 'DKB02';
    end if;
    v_target := v_line.outgoing_payment_id;
  elsif public.bank_line_carries(v_line.id, p_outgoing_payment_id) then
    v_target := p_outgoing_payment_id;
  else
    raise exception 'this movement does not carry that payment' using errcode = 'DKB02';
  end if;
  select a.* into v_alloc from public.purchase_settlement_allocations a
    join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
   where a.workspace_id = v_ws and a.payment_id = v_target and a.kind = 'payment'
     and o.creditor_kind = 'supplier'
     and not exists (select 1 from public.purchase_settlement_allocations r where r.original_allocation_id = a.id);
  if v_alloc.id is null then
    raise exception 'this payment pays no bill: undo the reconciliation alone' using errcode = 'DKB02';
  end if;
  select * into v_ob from public.purchase_obligations where id = v_alloc.obligation_id;
  -- The bank line first (the payment is reported again), then the payment of the bill is reversed: both called.
  v_unlinked := public.unreconcile_bank_line_out_v1(p_line_id, p_reason, p_request_id, v_target);
  v_reversed := public.reverse_purchase_allocation_v1(v_ws, v_alloc.id, v_ob.revision, p_reason, p_request_id);
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', p_line_id, 'outgoing_payment_id', v_alloc.payment_id,
    'unreconciliation_id', v_unlinked ->> 'unreconciliation_id', 'allocation_id', v_reversed ->> 'allocation_id',
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.reverse_bank_line_bill_payment_v1(uuid, text, uuid, uuid) from public, anon;
grant execute on function public.reverse_bank_line_bill_payment_v1(uuid, text, uuid, uuid) to authenticated;

-- The three-parameter call of the last release: the line's only payment.

-- the patches below replace text at asserted anchors

-- ── #5201: a new bill names the debit it is recorded from ───────────────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.save_purchase_draft_v1(uuid, uuid, integer, jsonb)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_cat_text text;
begin
$o$,
    $n$  v_cat_text text;
  -- #5201: the bank debit a new bill is recorded from.
  v_source_line uuid := nullif(p_payload ->> 'source_bank_line_id', '')::uuid;
begin
$n$);
  if v_def is null then raise exception 'save_purchase_draft_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$    -- #4512: a category named by identity or by its code is one of the business's own; none is a draft not yet categorised
    if nullif(p_payload ->> 'category_id', '') is not null or v_cat_given is not null then
      select r.category_id, r.snapshot into v_cat_id, v_cat_text
$o$,
    $n$    -- #5201: an open debit of this space with something left, which no other live bill names.
    if v_source_line is not null then
      -- The gate of the other bank writes: no assistant's token, the bank import on, and the right to read it.
      if public.mcp_is_delegated() or not public.feature_effective(p_workspace_id, 'bankImport')
         or not (public.bank_statement_reader(p_workspace_id)
                 or public.has_permission(p_workspace_id, 'recordOutgoingPayments')) then
        raise exception 'you may not read the bank statements' using errcode = '42501';
      end if;
      if v_kind <> 'bill' or not exists (
           select 1 from public.bank_statement_lines l
            where l.id = v_source_line and l.workspace_id = p_workspace_id and l.amount_cents < 0
              and l.state = 'open' and l.invoice_id is null and public.bank_line_left_cents(l) > 0) then
        raise exception 'a bill is recorded from an open debit of this space''s bank' using errcode = 'DKB02';
      end if;
      if exists (select 1 from public.purchase_documents d
                  where d.workspace_id = p_workspace_id and d.source_bank_line_id = v_source_line
                    and d.state not in ('rejected', 'cancelled')) then
        raise exception 'this bank movement already has a bill' using errcode = 'DKB01';
      end if;
    end if;
    -- #4512: a category named by identity or by its code is one of the business's own; none is a draft not yet categorised
    if nullif(p_payload ->> 'category_id', '') is not null or v_cat_given is not null then
      select r.category_id, r.snapshot into v_cat_id, v_cat_text
$n$);
  if v_def is null then raise exception 'save_purchase_draft_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$payer_member_id, original_document_id)
$o$,
    $n$payer_member_id, original_document_id, source_bank_line_id)
$n$);
  if v_def is null then raise exception 'save_purchase_draft_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$v_me, v_payer, v_payer_member, v_original)
$o$,
    $n$v_me, v_payer, v_payer_member, v_original, v_source_line)
$n$);
  if v_def is null then raise exception 'save_purchase_draft_v1: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.save_purchase_draft_v1(uuid, uuid, integer, jsonb) from public, anon;
grant execute on function public.save_purchase_draft_v1(uuid, uuid, integer, jsonb) to authenticated;

-- ── the lines: what is left, the payments carried, the bill waiting ─────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.bank_statement_lines_v1(uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_takes_payouts boolean;
$o$,
    $n$  v_takes_payouts boolean;
  v_reads_bills boolean;
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 0a is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
$o$,
    $n$  v_takes_payouts := public.is_owner_of(v_ws) or public.has_permission(v_ws, 'issueInvoices');
  -- #5201: the bill recorded from a debit, for who reads the payments, pays bills or manages purchases.
  v_reads_bills := v_sees_payments or v_pays_bills or public.has_permission(v_ws, 'managePurchases');
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 0b is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$      'bill_payment', l.outgoing_payment_id is not null and exists (
$o$,
    $n$      -- #5202: what is left of a movement out, and the payments it carries, first one first.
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
      'bill_payment', l.outgoing_payment_id is not null and exists (
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_sees_payments then
$o$,
    $n$        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_sees_payments then
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 2 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$                     order by p.reported_paid_on desc)
$o$,
    $n$                     order by p.amount_cents = public.bank_line_left_cents(l) desc, p.reported_paid_on desc)
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 3 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
$o$,
    $n$and p.currency = l.currency and p.amount_cents <= public.bank_line_left_cents(l)), '[]'::jsonb)
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 4 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_pays_bills then
$o$,
    $n$        when l.amount_cents < 0 and l.invoice_id is null and l.state = 'open'
             and public.bank_line_left_cents(l) > 0 and v_pays_bills then
$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 5 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$order by b.remaining_cents = -l.amount_cents desc$o$,
    $n$order by b.remaining_cents = public.bank_line_left_cents(l) desc$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 6 is not found exactly once' using errcode = 'P0001'; end if;
  v_def := pg_temp.anchor_replace(v_def,
    $o$where b.remaining_cents >= -l.amount_cents), '[]'::jsonb)$o$,
    $n$where b.remaining_cents > 0), '[]'::jsonb)$n$);
  if v_def is null then raise exception 'bank_statement_lines_v1: anchor 7 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

-- ── #5202: the other ends refuse a movement that carries a payment ────────
do $patch$
declare
  v_def text := pg_get_functiondef('public.set_aside_bank_line_v1(uuid, text, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if public.bank_line_status(v_line) <> 'open' then
$o$,
    $n$  -- #5202: a movement partly paid reads open and is no such end.
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
$n$);
  if v_def is null then raise exception 'set_aside_bank_line_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.set_aside_bank_line_v1(uuid, text, text, uuid) from public, anon;
grant execute on function public.set_aside_bank_line_v1(uuid, text, text, uuid) to authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.link_bank_line_payout_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if public.bank_line_status(v_line) <> 'open' then
$o$,
    $n$  -- #5202: a movement partly paid reads open and is no such end.
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
$n$);
  if v_def is null then raise exception 'link_bank_line_payout_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.link_bank_line_payout_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.link_bank_line_payout_v1(uuid, uuid, uuid) to authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.reconcile_bank_line_refund_v1(uuid, uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if public.bank_line_status(v_line) <> 'open' then
$o$,
    $n$  -- #5202: a movement partly paid reads open and is no such end.
  if public.bank_line_status(v_line) <> 'open' or not public.bank_line_is_unmapped(v_line) then
$n$);
  if v_def is null then raise exception 'reconcile_bank_line_refund_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) to authenticated;

-- ── #5201: the bank lines of a purchase, read only ──────────────────────────
-- The line a bill was recorded from, and the lines that carry a payment of it not reversed; for who reads the bank
-- statements in a space where they are on, with the gates of bank_statement_lines_v1. Anyone else reads nothing.
create or replace function public.purchase_bank_lines_v1(p_workspace_id uuid, p_purchase_id uuid)
returns jsonb language plpgsql stable security definer set search_path = public as $fn$
declare
  v_sees_payments boolean;
  v_reads_bill boolean;
begin
  if public.mcp_is_delegated()
     or not public.feature_effective(p_workspace_id, 'bankImport')
     or not public.bank_statement_reader(p_workspace_id) then
    return jsonb_build_object('from', null, 'paid_by', '[]'::jsonb);
  end if;
  -- The gates of bank_statement_lines_v1: the payments made for who reads them; the line a bill was recorded from
  -- for who also reads the bill (the payments, paying bills or managing purchases).
  v_sees_payments := public.is_owner_of(p_workspace_id)
    or public.has_permission(p_workspace_id, 'viewFinances')
    or public.has_permission(p_workspace_id, 'recordOutgoingPayments');
  v_reads_bill := v_sees_payments or public.has_permission(p_workspace_id, 'managePurchases');
  return jsonb_build_object(
    'from', case when v_reads_bill then
             (select jsonb_build_object('id', l.id, 'statement_id', l.statement_id, 'booking_date', l.booking_date,
                      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
                      'counterparty_name', l.counterparty_name, 'reference', l.reference)
               from public.purchase_documents pd
               join public.bank_statement_lines l on l.id = pd.source_bank_line_id
              where pd.workspace_id = p_workspace_id and pd.id = p_purchase_id) end,
    'paid_by', case when not v_sees_payments then '[]'::jsonb else
             coalesce((select jsonb_agg(jsonb_build_object('id', l.id, 'statement_id', l.statement_id,
                      'booking_date', l.booking_date, 'value_date', l.value_date, 'amount_cents', l.amount_cents,
                      'currency', l.currency, 'counterparty_name', l.counterparty_name, 'reference', l.reference,
                      'paid_cents', x.paid_cents)
                      order by l.booking_date, l.position)
               from (select c.line_id, sum(a.amount_cents) as paid_cents
                       from public.purchase_obligations o
                       join public.purchase_settlement_allocations a
                         on a.workspace_id = o.workspace_id and a.obligation_id = o.id and a.kind = 'payment'
                        and not exists (select 1 from public.purchase_settlement_allocations r
                                         where r.original_allocation_id = a.id)
                       join lateral (select l2.id as line_id from public.bank_statement_lines l2
                                      where l2.outgoing_payment_id = a.payment_id
                                     union all
                                     select b.line_id from public.bank_line_payments b
                                      where b.outgoing_payment_id = a.payment_id) c on true
                      where o.workspace_id = p_workspace_id and o.purchase_id = p_purchase_id
                      group by c.line_id) x
               join public.bank_statement_lines l on l.id = x.line_id), '[]'::jsonb) end);
end;
$fn$;
revoke execute on function public.purchase_bank_lines_v1(uuid, uuid) from public, anon;
grant execute on function public.purchase_bank_lines_v1(uuid, uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1208);
