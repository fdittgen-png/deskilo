-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.unmatch_bank_line_in_v1(p_line_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_me uuid;
  v_line public.bank_statement_lines;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_first uuid;
  v_rest_at timestamptz;
  v_event public.events;
  v_done public.bank_line_unmatches;
  v_taken public.bank_line_payment_reversals;
  v_credit public.ledger_entries;
  v_day date;
  v_back uuid;
  v_taken_id uuid;
  v_unmatch uuid := gen_random_uuid();
  v_reversal uuid := gen_random_uuid();
  v_reason text := left(btrim(coalesce(p_reason, '')), 300);
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  if p_request_id is null then
    raise exception 'a request id is required' using errcode = '22023';
  end if;
  -- The order of the locks is fixed: the line, the invoice, its links.
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  -- The same request again answers what it answered and changes nothing.
  select * into v_done from public.bank_line_unmatches
   where workspace_id = v_ws and request_id = p_request_id;
  if v_done.id is not null then
    if v_done.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = '22023';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', v_done.invoice_id,
      'payment_ledger_id', v_done.payment_ledger_id, 'unmatch_id', v_done.id,
      'status', public.bank_line_status(v_line));
  end if;
  select * into v_taken from public.bank_line_payment_reversals
   where workspace_id = v_ws and request_id = p_request_id;
  if v_taken.id is not null then
    if v_taken.line_id <> p_line_id then
      raise exception 'this request id was already used for a different request' using errcode = 'DKG30';
    end if;
    return jsonb_build_object('id', p_line_id, 'invoice_id', null,
      'payment_ledger_id', v_taken.payment_ledger_id, 'reversal_id', v_taken.id,
      'status', public.bank_line_status(v_line));
  end if;
  -- BK1 (#5213): a line attached to a customer's declared payment is detached; the payment keeps its invoices.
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
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice: undo its reconciliation' using errcode = 'DKB02';
  end if;
  if v_line.payment_ledger_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;

  -- #5136 L3: a customer's payment taken from the line (take_bank_line_payment_v1) is taken back. Nothing assigned it
  -- to an invoice or moved it since; a correcting refund charge of the same amount on the same member reverses its
  -- credit, as a till reversal's does, and the credit counts as used whole (payment_used_cents); the line is open
  -- again. The reason stays in the record, which the member cannot read. A line a match left (0660) is not this.
  if v_line.invoice_id is null
     and exists (select 1 from public.bank_line_customer_payments c
                  where c.line_id = v_line.id and c.payment_ledger_id = v_line.payment_ledger_id) then
    select * into v_credit from public.ledger_entries where id = v_line.payment_ledger_id for update;
    if exists (select 1 from public.invoice_match_payments p
                where p.payment_ledger_id = v_credit.id or p.credit_ledger_id = v_credit.id)
       or exists (select 1 from public.invoice_matches m
                   where m.payment_ledger_id = v_credit.id or m.credit_ledger_id = v_credit.id) then
      raise exception 'this payment is assigned to an invoice: undo that assignment first' using errcode = 'DKB04';
    end if;
    if exists (select 1 from public.ledger_credit_moves m
                where m.from_credit_id = v_credit.id or m.reversal_ledger_id = v_credit.id) then
      raise exception 'this payment was moved to another customer: move it back first' using errcode = 'DKB04';
    end if;
    v_day := coalesce(v_credit.occurred_on, public.book_local_day(v_ws, v_credit.created_at));
    if public.book_period_closed(v_ws, v_day) then
      raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
    end if;
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on, allocation_mode)
    values (v_ws, v_credit.member_id, 'charge', 'refund', v_credit.amount_cents,
            left('Correction of a payment recorded from the bank: ' || coalesce(v_credit.description, ''), 200),
            v_credit.period, v_day, v_credit.allocation_mode)
    returning id into v_back;
    insert into public.bank_line_payment_reversals
      (workspace_id, line_id, payment_ledger_id, reversal_ledger_id, member_id, amount_cents, reason, request_id,
       actor_member_id)
    values (v_ws, v_line.id, v_credit.id, v_back, v_credit.member_id, v_credit.amount_cents, v_reason, p_request_id,
            v_me)
    returning id into v_taken_id;
    update public.bank_statement_lines
       set payment_ledger_id = null, matched_by_member_id = null, matched_at = null
     where id = v_line.id
    returning * into v_line;
    return jsonb_build_object('id', v_line.id, 'invoice_id', null, 'payment_ledger_id', v_credit.id,
      'reversal_id', v_taken_id, 'status', public.bank_line_status(v_line));
  end if;

  select * into v_invoice from public.invoices
   where id = v_line.invoice_id and workspace_id = v_ws for update;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id for update;
  select * into v_pay from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = v_line.payment_ledger_id for update;
  -- The state is read AGAIN under the locks: what was true when the screen
  -- was drawn is not what is decided on.
  if v_invoice.id is null or v_match.invoice_id is null or v_pay.invoice_id is null then
    raise exception 'this movement settles no invoice' using errcode = 'DKB01';
  end if;
  select * into v_event from public.events where id = v_pay.event_id;
  if v_match.status is distinct from 'confirmed' or v_event.status is distinct from 'confirmed' then
    raise exception 'this match awaits its validation: reject it there' using errcode = 'DKB01';
  end if;
  if v_pay.resolution = 'over_credit_note' or v_pay.credit_ledger_id is not null
     or v_match.credit_ledger_id is not null or v_match.writeoff_at is not null
     or v_invoice.settled_by_invoice_id is not null
     or exists (select 1 from public.invoices s where s.settled_by_invoice_id = v_invoice.id) then
    raise exception 'this match did more than link a payment: it cannot be undone here' using errcode = 'DKB04';
  end if;
  -- The aggregate must be the sum of its payments: a match whose amount the
  -- payments do not explain is not restated by guesswork.
  if v_match.paid_cents is distinct from
     (select sum(amount_cents) from public.invoice_match_payments where invoice_id = v_invoice.id) then
    raise exception 'the payments of this invoice do not add up to its match' using errcode = 'DKB05';
  end if;
  -- Each payment's booking date, as 0101 books it: the invoice's FIRST
  -- payment is booked when it was submitted (its validation changes the
  -- status only), an ADDITIONAL one when it was confirmed (the aggregate
  -- takes the decision's moment). The latest other payment by that date is
  -- what the match is restated from.
  select id into v_first from public.invoice_match_payments
   where invoice_id = v_invoice.id order by matched_at, id limit 1;
  select p.id, case when p.id = v_first then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_invoice.id and p.payment_ledger_id <> v_line.payment_ledger_id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments where id = v_rest_id;
  -- Two payments submitted in one transaction share their matched_at (rows
  -- older than this file): which was first cannot be told, so nothing is
  -- restated by guesswork.
  if exists (select 1 from public.invoice_match_payments
              where invoice_id = v_invoice.id and id <> v_first
                and matched_at = (select matched_at from public.invoice_match_payments where id = v_first)) then
    raise exception 'the order of the payments of this invoice cannot be told' using errcode = 'DKB05';
  end if;
  -- The first payment goes last: once it is gone, which remaining payment
  -- was additional (booked at its confirmation) would have to be guessed.
  if v_pay.id = v_first and v_rest_id is not null then
    raise exception 'undo the later payments of this invoice first' using errcode = 'DKB07';
  end if;
  -- The payment undone, the match and the date the match would take: none
  -- of them may stand in a closed period of the books.
  if public.book_period_closed(v_ws, public.book_local_day(v_ws,
       coalesce(v_match.writeoff_at,
                case when v_pay.id = v_first then v_pay.matched_at
                     else coalesce(v_event.decided_at, v_pay.matched_at) end)))
     or public.book_period_closed(v_ws, public.book_local_day(v_ws, coalesce(v_match.writeoff_at, v_match.matched_at)))
     or (v_rest.invoice_id is not null and public.book_period_closed(v_ws,
           public.book_local_day(v_ws, coalesce(v_match.writeoff_at, v_rest_at)))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
  end if;

  -- The record of the reversal first, then the match goes; the credit stays.
  -- The subject is the acting staff member, never the invoice's member (events_select
  -- lets a subject read its events), and the reason is not in the payload: it
  -- stays in bank_line_unmatches, which the invoice's member cannot read.
  insert into public.events
    (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values
    (v_reversal, v_ws, 'invoice_payment_reversed', 'created', v_me, v_me,
     jsonb_build_object(
       'invoice_id', v_invoice.id, 'number', v_invoice.number,
       'line_id', v_line.id, 'payment_ledger_id', v_line.payment_ledger_id,
       'amount_cents', v_pay.amount_cents, 'resolution', v_pay.resolution,
       'original_event_id', v_pay.event_id, 'unmatch_id', v_unmatch),
     'applied', now());
  insert into public.bank_line_unmatches
    (id, workspace_id, line_id, invoice_id, payment_ledger_id, amount_cents, resolution,
     matched_by_member_id, matched_at, original_event_id, reversal_event_id,
     reason, request_id, actor_member_id)
  values
    (v_unmatch, v_ws, v_line.id, v_invoice.id, v_line.payment_ledger_id, v_pay.amount_cents,
     v_pay.resolution, v_line.matched_by_member_id, v_line.matched_at, v_pay.event_id, v_reversal,
     v_reason, p_request_id, v_me);
  delete from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = v_line.payment_ledger_id;
  -- The last payment of the invoice: the match goes. Otherwise the match is
  -- what the remaining payments make it, as match_invoice (0104) builds it:
  -- their sum, and the latest one's link, event, note and date. Less than the
  -- total is a part payment, accepted as such.
  if v_rest.invoice_id is null then
    delete from public.invoice_matches where invoice_id = v_invoice.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_invoice.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), v_reason),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_invoice.id;
  end if;
  update public.bank_statement_lines
     set invoice_id = null, matched_by_member_id = null, matched_at = null
   where id = v_line.id
  returning * into v_line;
  return jsonb_build_object('id', v_line.id, 'invoice_id', v_invoice.id,
    'payment_ledger_id', v_line.payment_ledger_id, 'unmatch_id', v_unmatch,
    'remaining_cents', coalesce((select paid_cents from public.invoice_matches where invoice_id = v_invoice.id), 0),
    'status', public.bank_line_status(v_line));
end;
$function$
