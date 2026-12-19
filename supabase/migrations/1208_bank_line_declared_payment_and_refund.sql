-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
-- (two append-only tables; no new line state: an attached line reads 'matched' or 'recorded' as bank_line_status
--  already answers, a refund's movement reads 'reconciled', a state an app of the last release reads; three commands
--  and one helper; bank_line_status, bank_line_facts and bank_statement_lines_v1 restated whole with their
--  parameters unchanged; unmatch_bank_line_in_v1, reconcile_bank_line_out_v1 and pay_bill_from_bank_line_v1
--  patched at anchors. An app of the last release shows a refund's movement as reconciled, and its undo of it is
--  refused with DKB01: the movement reconciles no payment reported as made.)
--
-- BK1 of #5136: two more rows of "What a line can become".
--
--   #5213  money in is attached to a payment the customer already declared (attach_bank_line_payment_v1): a
--          confirmed declaration's credit (ledger_entries.event_id names the payment event; respond_to_event writes
--          it, apply_declared_payment_claim settles the invoices it names) of exactly the line's amount, in the
--          business's currency, that no line holds and that was not moved to another customer. The command only sets
--          the line's payment, who and when: no second credit, no allocation changes, and the line reads what
--          bank_line_status answers for that payment ('matched' once its invoices took it whole). Right:
--          issueInvoices, as L1. Its undo is L3's (unmatch_bank_line_in_v1): the line is detached with a reason and
--          is open again; the invoices stay settled by the payment.
--   #5204  money out is the refund paid on a credit note (reconcile_bank_line_refund_v1): settle_credit_invoice
--          records a refund as a confirmed match 'refunded' of the credit note and writes no outgoing payment. The
--          line names the credit note (bank_statement_lines.invoice_id, which money out never named before), of the
--          line's currency, refunded for exactly the line's amount, and paid back by no other line; the books read
--          the line's value date for the refund (bank_line_facts). Right: recordOutgoingPayments, as L4. Its undo
--          (unreconcile_bank_line_refund_v1) reopens the line with a reason.
--
-- Each command takes a request id; the same request answers what it answered. The records stay (bank_line_links,
-- bank_line_unlinks). bank_statement_lines_v1 lists the declared payments money in could be, for the person who may
-- attach them (issueInvoices, who reads every payment), and the refunded credit notes money out could have paid,
-- for the person who may reconcile it (recordOutgoingPayments; every reader of the lines reads the invoices).
--
-- Refusals of the new commands: 42501 (a stranger, a member without the right, an assistant's token: the bank's
-- actor check), DKN01 (an unknown line), 0A000 (bankImport off), DKB02 (no request id, no reason, a line to review,
-- a duplicate, the wrong direction, an unknown payment or credit note, another currency or amount, a refund awaiting
-- its validation, a payment moved to another customer), DKG30 (a request id used for another request), DKB01
-- (decided meanwhile: the line is no longer open, or the payment or the refund is held by another line, or the line
-- is attached to nothing).

-- ── the records ─────────────────────────────────────────────────────────────
create table public.bank_line_links (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  kind text not null check (kind in ('declared', 'refund')),
  payment_ledger_id uuid references public.ledger_entries(id),
  invoice_id uuid references public.invoices(id),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  check ((kind = 'declared') = (payment_ledger_id is not null)),
  check ((kind = 'refund') = (invoice_id is not null)),
  constraint bank_line_links_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_links');
select public.ensure_table_guards('public.bank_line_links', array['viewFinances', 'issueInvoices'], null);
create index bank_line_links_line on public.bank_line_links (line_id);

create table public.bank_line_unlinks (
  id uuid primary key default gen_random_uuid(),
  workspace_id uuid not null references public.workspaces(id) on delete cascade,
  line_id uuid not null references public.bank_statement_lines(id) on delete cascade,
  link_id uuid not null references public.bank_line_links(id),
  reason text not null check (char_length(reason) between 1 and 300),
  request_id uuid not null,
  actor_member_id uuid not null,
  foreign key (workspace_id, actor_member_id) references public.members (workspace_id, id),
  constraint bank_line_unlinks_once unique (link_id),
  constraint bank_line_unlinks_request unique (workspace_id, request_id)
);
select public.ensure_system_columns('bank_line_unlinks');
select public.ensure_table_guards('public.bank_line_unlinks', array['viewFinances', 'issueInvoices'], null);
create index bank_line_unlinks_line on public.bank_line_unlinks (line_id);

-- ── the line: money out names a credit note it paid back, alone and once ───
alter table public.bank_statement_lines
  add constraint bank_statement_lines_refund_alone
    check (amount_cents > 0 or invoice_id is null or outgoing_payment_id is null);
create unique index bank_statement_lines_refund_once
  on public.bank_statement_lines (invoice_id) where invoice_id is not null and amount_cents < 0;

-- ── where a line stands: money out that paid back a refund is reconciled ───
-- restates 0717: 2 of 21 lines change
create or replace function public.bank_line_status(l public.bank_statement_lines)
returns text language sql stable security definer set search_path = public as $fn$
  select case
    when l.outgoing_payment_id is not null then 'reconciled'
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
revoke execute on function public.bank_line_status(public.bank_statement_lines) from public, anon;

-- ── the bank's facts of an invoice: also the movement that paid back a refund ─
-- restates 0641
create or replace function public.bank_line_facts(p_workspace_id uuid, p_invoice_id uuid)
returns jsonb language sql stable set search_path = public as $fn$
  with lines as (
    select l.value_date, l.reference
      from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and ((l.payment_ledger_id is not null
             and l.payment_ledger_id in (
                   select pay.payment_ledger_id
                     from public.invoice_match_payments pay
                    where pay.workspace_id = p_workspace_id and pay.invoice_id = p_invoice_id))
            -- BK1 (#5204): the movement out that paid back a refunded credit note names it.
            or (l.amount_cents < 0 and l.invoice_id = p_invoice_id))
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$fn$;
revoke execute on function public.bank_line_facts(uuid, uuid) from public, anon;
grant execute on function public.bank_line_facts(uuid, uuid) to authenticated;

-- the patches below replace text at asserted anchors
create or replace function pg_temp.anchor_replace(p_def text, p_old text, p_new text)
returns text language plpgsql as $f$
begin
  if p_def is null or (length(p_def) - length(replace(p_def, p_old, ''))) / length(p_old) <> 1 then return null; end if;
  return replace(p_def, p_old, p_new);
end
$f$;

-- ── a movement out that paid back a refund reconciles no payment as well ───
do $patch$
declare
  v_def text := pg_get_functiondef('public.reconcile_bank_line_out_v1(uuid, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_line.outgoing_payment_id is not null then
$o$,
    $n$  if v_line.outgoing_payment_id is not null or v_line.invoice_id is not null then
$n$);
  if v_def is null then raise exception 'reconcile_bank_line_out_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.reconcile_bank_line_out_v1(uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_out_v1(uuid, uuid) to authenticated;

do $patch$
declare
  v_def text := pg_get_functiondef('public.pay_bill_from_bank_line_v1(uuid, uuid, integer, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_line.outgoing_payment_id is not null then
$o$,
    $n$  if v_line.outgoing_payment_id is not null or v_line.invoice_id is not null then
$n$);
  if v_def is null then raise exception 'pay_bill_from_bank_line_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, integer, uuid) from public, anon;
grant execute on function public.pay_bill_from_bank_line_v1(uuid, uuid, integer, uuid) to authenticated;

-- ── the undo of both: the line lets go of what it was attached to ──────────
-- Called by an undo command that authorised the caller and locked the line. The record of the link and of its
-- undo stays; nothing in the books moves.
create or replace function public.bank_line_unlink(p_ws uuid, p_me uuid, p_line_id uuid, p_kind text, p_reason text,
                                                   p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_line public.bank_statement_lines;
  v_done public.bank_line_unlinks;
  v_link public.bank_line_links;
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
  v_id uuid;
begin
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unlinks
   where workspace_id = p_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'unlink_id', v_done.id, 'link_id', v_done.link_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_reason = '' then
    raise exception 'state why the movement is detached' using errcode = 'DKB02';
  end if;
  select * into v_link from public.bank_line_links k
   where k.line_id = p_line_id and k.kind = p_kind
     and ((p_kind = 'declared' and k.payment_ledger_id = v_line.payment_ledger_id)
          or (p_kind = 'refund' and k.invoice_id = v_line.invoice_id))
     and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id);
  if v_link.id is null then
    raise exception 'this movement is attached to nothing' using errcode = 'DKB01';
  end if;
  insert into public.bank_line_unlinks (workspace_id, line_id, link_id, reason, request_id, actor_member_id)
  values (p_ws, p_line_id, v_link.id, v_reason, p_request_id, p_me)
  returning id into v_id;
  -- Open again: the declared payment keeps its invoices, the refund stays recorded; a line may take them again.
  if p_kind = 'declared' then
    update public.bank_statement_lines
       set payment_ledger_id = null, matched_by_member_id = null, matched_at = null
     where id = p_line_id
    returning * into v_line;
  else
    update public.bank_statement_lines
       set invoice_id = null, matched_by_member_id = null, matched_at = null
     where id = p_line_id
    returning * into v_line;
  end if;
  return jsonb_build_object('id', p_line_id, 'unlink_id', v_id, 'link_id', v_link.id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.bank_line_unlink(uuid, uuid, uuid, text, text, uuid) from public, anon, authenticated;

-- ── #5213: money in attached to a payment the customer already declared ────
create or replace function public.attach_bank_line_payment_v1(p_line_id uuid, p_payment_ledger_id uuid,
                                                              p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_credit public.ledger_entries;
  v_link uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_links
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.payment_ledger_id is distinct from p_payment_ledger_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'link_id', v_done.id, 'payment_ledger_id', v_done.payment_ledger_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement is nobody''s payment' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out is no customer''s payment' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is not null or public.bank_line_status(v_line) <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  -- A member's account is kept in the business's currency: a movement in another one is no payment on it.
  if v_line.currency is distinct from (select upper(w.currency_code) from public.workspaces w where w.id = v_ws) then
    raise exception 'the movement is in another currency than the business' using errcode = 'DKB02';
  end if;
  -- A declared payment: the credit respond_to_event wrote when the declaration was confirmed.
  select * into v_credit from public.ledger_entries
   where id = p_payment_ledger_id and workspace_id = v_ws for update;
  if v_credit.id is null or v_credit.kind <> 'credit' or v_credit.category <> 'payment'
     or v_credit.event_id is null then
    raise exception 'unknown declared payment' using errcode = 'DKB02';
  end if;
  if v_credit.amount_cents <> v_line.amount_cents then
    raise exception 'the declared payment and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.ledger_credit_moves m
              where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
    raise exception 'this payment was moved to another customer' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.bank_statement_lines o where o.payment_ledger_id = v_credit.id) then
    raise exception 'this payment is already held by another movement' using errcode = 'DKB01';
  end if;
  -- Only the line's payment, who and when: the credit and its allocations stay as they are.
  insert into public.bank_line_links (workspace_id, line_id, kind, payment_ledger_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'declared', v_credit.id, p_request_id, v_me)
  returning id into v_link;
  update public.bank_statement_lines
     set payment_ledger_id = v_credit.id, matched_by_member_id = v_me, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'payment_ledger_id', v_credit.id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.attach_bank_line_payment_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.attach_bank_line_payment_v1(uuid, uuid, uuid) to authenticated;

-- ── #5213: its undo is L3's, extended: the line is detached, the payment stays ─
do $patch$
declare
  v_def text := pg_get_functiondef('public.unmatch_bank_line_in_v1(uuid, text, uuid)'::regprocedure);
begin
  v_def := pg_temp.anchor_replace(v_def,
    $o$  if v_reason = '' then
    raise exception 'state why the match is undone' using errcode = '22023';
  end if;
$o$,
    $n$  -- BK1 (#5213): a line attached to a customer's declared payment is detached; the payment keeps its invoices.
  if exists (select 1 from public.bank_line_unlinks u where u.workspace_id = v_ws and u.request_id = p_request_id)
     or exists (select 1 from public.bank_line_links k
                 where k.line_id = v_line.id and k.kind = 'declared'
                   and k.payment_ledger_id = v_line.payment_ledger_id
                   and not exists (select 1 from public.bank_line_unlinks u where u.link_id = k.id)) then
    return public.bank_line_unlink(v_ws, v_me, v_line.id, 'declared', v_reason, p_request_id);
  end if;
  if v_reason = '' then
    raise exception 'state why the match is undone' using errcode = '22023';
  end if;
$n$);
  if v_def is null then raise exception 'unmatch_bank_line_in_v1: anchor 1 is not found exactly once' using errcode = 'P0001'; end if;
  execute v_def;
end
$patch$;
revoke execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unmatch_bank_line_in_v1(uuid, text, uuid) to authenticated;

-- ── #5204: money out is the refund paid on a credit note ───────────────────
create or replace function public.reconcile_bank_line_refund_v1(p_line_id uuid, p_invoice_id uuid, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_done public.bank_line_links;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_link uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  -- The order of the locks is fixed: the line, the credit note.
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  select * into v_done from public.bank_line_links
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id or v_done.invoice_id is distinct from p_invoice_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'link_id', v_done.id, 'invoice_id', v_done.invoice_id,
      'replayed', true, 'status', public.bank_line_status(v_line));
  end if;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement paid nothing back' using errcode = 'DKB02';
  end if;
  if v_line.amount_cents >= 0 then
    raise exception 'money in pays back no refund' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) <> 'open' then
    raise exception 'this movement is not open' using errcode = 'DKB01';
  end if;
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = v_ws for update;
  if v_invoice.id is null or v_invoice.total_cents >= 0 or v_invoice.voided_at is not null then
    raise exception 'unknown credit note' using errcode = 'DKB02';
  end if;
  if v_invoice.currency <> v_line.currency then
    raise exception 'the credit note is in another currency than the movement' using errcode = 'DKB02';
  end if;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id;
  if v_match.invoice_id is null or v_match.resolution is distinct from 'refunded' then
    raise exception 'this credit note was not refunded' using errcode = 'DKB02';
  end if;
  if v_match.status is distinct from 'confirmed' then
    raise exception 'this refund awaits its validation' using errcode = 'DKB02';
  end if;
  if v_match.paid_cents <> -v_line.amount_cents then
    raise exception 'the refund and the movement differ in amount' using errcode = 'DKB02';
  end if;
  if exists (select 1 from public.bank_statement_lines o
              where o.invoice_id = v_invoice.id and o.amount_cents < 0) then
    raise exception 'this refund was paid by another movement' using errcode = 'DKB01';
  end if;
  -- The line names the credit note: no payment out is written, the refund stays as it was recorded.
  insert into public.bank_line_links (workspace_id, line_id, kind, invoice_id, request_id, actor_member_id)
  values (v_ws, p_line_id, 'refund', v_invoice.id, p_request_id, v_me)
  returning id into v_link;
  update public.bank_statement_lines
     set invoice_id = v_invoice.id, matched_by_member_id = v_me, matched_at = now()
   where id = p_line_id
  returning * into v_line;
  return jsonb_build_object('id', p_line_id, 'link_id', v_link, 'invoice_id', v_invoice.id,
    'replayed', false, 'status', public.bank_line_status(v_line));
end;
$fn$;
revoke execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) from public, anon;
grant execute on function public.reconcile_bank_line_refund_v1(uuid, uuid, uuid) to authenticated;

create or replace function public.unreconcile_bank_line_refund_v1(p_line_id uuid, p_reason text, p_request_id uuid)
returns jsonb language plpgsql security definer set search_path = public as $fn$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
begin
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = 'DKN01'; end if;
  v_me := public.bank_import_actor(v_ws, 'recordOutgoingPayments');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = 'DKB02';
  end if;
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if v_line.amount_cents > 0 then
    raise exception 'money in paid back no refund' using errcode = 'DKB02';
  end if;
  return public.bank_line_unlink(v_ws, v_me, p_line_id, 'refund', p_reason, p_request_id);
end;
$fn$;
revoke execute on function public.unreconcile_bank_line_refund_v1(uuid, text, uuid) from public, anon;
grant execute on function public.unreconcile_bank_line_refund_v1(uuid, text, uuid) to authenticated;

-- ── the lines, with what #5213 and #5204 need ──────────────────────────────
-- restates 0603: 131 of 179 lines change (the patches of 1202 and 1207 carried, and the declared payment, its candidates and the refund candidates)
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
  return coalesce((
    select jsonb_agg(jsonb_build_object(
      'id', l.id, 'position', l.position, 'booking_date', l.booking_date,
      'value_date', l.value_date, 'amount_cents', l.amount_cents, 'currency', l.currency,
      'transaction_id', l.transaction_id, 'counterparty_name', l.counterparty_name,
      'counterparty_iban', l.counterparty_iban, 'reference', l.reference,
      'end_to_end_id', l.end_to_end_id, 'remittance', l.remittance,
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
      'bill_payment', l.outgoing_payment_id is not null and exists (
          select 1 from public.purchase_settlement_allocations a
            join public.purchase_obligations o on o.id = a.obligation_id and o.workspace_id = a.workspace_id
           where a.workspace_id = l.workspace_id and a.payment_id = l.outgoing_payment_id
             and a.kind = 'payment' and o.creditor_kind = 'supplier'
             and not exists (select 1 from public.purchase_settlement_allocations r
                              where r.original_allocation_id = a.id)),
      'outgoing_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_sees_payments then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', p.id, 'amount_cents', p.amount_cents, 'paid_on', p.reported_paid_on,
                     'reference', p.reference,
                     'payee', coalesce(
                        (select public.profile_full_name(pr) from public.members m
                           join public.profiles pr on pr.id = m.user_id
                          where m.id = p.payee_member_id),
                        (select su.name from public.suppliers su where su.id = p.payee_supplier_id), ''))
                     order by p.reported_paid_on desc)
                     from public.outgoing_payments p
                    where p.workspace_id = l.workspace_id and p.state = 'reported'
                      and p.currency = l.currency and p.amount_cents = -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end,
      -- #5136 L5: the open bills of the line's currency of which at least the movement remains.
      'bill_candidates', case
        when l.amount_cents < 0 and l.outgoing_payment_id is null and l.state = 'open'
             and v_pays_bills then
          coalesce((select jsonb_agg(jsonb_build_object(
                     'id', b.id, 'revision', b.revision, 'supplier', b.supplier,
                     'reference', b.reference, 'due_on', b.due_on,
                     'amount_cents', b.amount_cents, 'remaining_cents', b.remaining_cents,
                     'iban_matches', b.iban_matches)
                     order by b.remaining_cents = -l.amount_cents desc, b.due_on nulls last, b.id)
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
            where b.remaining_cents >= -l.amount_cents), '[]'::jsonb)
        else '[]'::jsonb end)
      order by l.position)
      from public.bank_statement_lines l where l.statement_id = p_statement_id), '[]'::jsonb);
end;
$function$;
revoke execute on function public.bank_statement_lines_v1(uuid) from public, anon;
grant execute on function public.bank_statement_lines_v1(uuid) to authenticated;

notify pgrst, 'reload schema';

select public.set_deskilo_schema_version(1208);
