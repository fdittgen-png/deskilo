-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_line_unmatch_part(p_ws uuid, p_me uuid, p_line bank_statement_lines, p_invoice_id uuid, p_payment_ledger_id uuid, p_reason text, p_request_id uuid)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_line public.bank_statement_lines := p_line;
  v_invoice public.invoices;
  v_match public.invoice_matches;
  v_pay public.invoice_match_payments;
  v_rest public.invoice_match_payments;
  v_rest_id uuid;
  v_first uuid;
  v_rest_at timestamptz;
  v_event public.events;
  v_named boolean;
  v_next uuid;
  v_next_by uuid;
  v_next_at timestamptz;
  v_unmatch uuid := gen_random_uuid();
  v_reversal uuid := gen_random_uuid();
begin
  -- The order of the locks is fixed: the line (the caller's), the invoice, its links.
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = p_ws for update;
  select * into v_match from public.invoice_matches where invoice_id = v_invoice.id for update;
  select * into v_pay from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = p_payment_ledger_id for update;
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
  -- Each payment's booking date, as the matching books it: the invoice's FIRST
  -- payment is booked when it was submitted (its validation changes the
  -- status only), an ADDITIONAL one when it was confirmed (the aggregate
  -- takes the decision's moment). The latest other payment by that date is
  -- what the match is restated from.
  select q.id into v_first from public.invoice_match_payments q
   where q.invoice_id = v_invoice.id order by coalesce(q.booked_at, q.matched_at), q.matched_at, q.id limit 1;
  select p.id, case when p.id = v_first or p.booked_at is not null then p.matched_at else coalesce(e.decided_at, p.matched_at) end
    into v_rest_id, v_rest_at
    from public.invoice_match_payments p left join public.events e on e.id = p.event_id
   where p.invoice_id = v_invoice.id and p.payment_ledger_id <> p_payment_ledger_id
   order by 2 desc, p.id desc limit 1;
  select * into v_rest from public.invoice_match_payments where id = v_rest_id;
  -- Two payments submitted in one transaction can share their matched_at (old
  -- rows): which was first cannot be told, so nothing is restated by guesswork.
  if exists (select 1 from public.invoice_match_payments
              where invoice_id = v_invoice.id and id <> v_first and booked_at is null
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
  if public.book_period_closed(p_ws, public.book_local_day(p_ws,
       coalesce(v_match.writeoff_at,
                case when v_pay.id = v_first or v_pay.booked_at is not null then v_pay.matched_at
                     else coalesce(v_event.decided_at, v_pay.matched_at) end)))
     or public.book_period_closed(p_ws, public.book_local_day(p_ws, coalesce(v_match.writeoff_at, v_match.matched_at)))
     or (v_rest.invoice_id is not null and v_rest.booked_at is null and public.book_period_closed(p_ws,
           public.book_local_day(p_ws, coalesce(v_match.writeoff_at, v_rest_at)))) then
    raise exception 'this payment is dated inside a closed period of the books' using errcode = 'DKB06';
  end if;

  -- Whether this is the part the line itself names. Who matched any other part, and when, is read from the part.
  v_named := v_line.invoice_id is not distinct from v_invoice.id
             and v_line.payment_ledger_id is not distinct from p_payment_ledger_id;

  -- The record of the reversal first, then the match goes; the credit stays.
  -- The subject is the acting staff member, never the invoice's member (events_select
  -- lets a subject read its events), and the reason is not in the payload: it
  -- stays in bank_line_unmatches, which the invoice's member cannot read.
  insert into public.events
    (id, workspace_id, type, action, actor_member_id, subject_member_id, payload, status, decided_at)
  values
    (v_reversal, p_ws, 'invoice_payment_reversed', 'created', p_me, p_me,
     jsonb_build_object(
       'invoice_id', v_invoice.id, 'number', v_invoice.number,
       'line_id', v_line.id, 'payment_ledger_id', p_payment_ledger_id,
       'amount_cents', v_pay.amount_cents, 'resolution', v_pay.resolution,
       'original_event_id', v_pay.event_id, 'unmatch_id', v_unmatch),
     'applied', public.business_now(p_ws));
  insert into public.bank_line_unmatches
    (id, workspace_id, line_id, invoice_id, payment_ledger_id, amount_cents, resolution,
     matched_by_member_id, matched_at, original_event_id, reversal_event_id,
     reason, request_id, actor_member_id)
  values
    (v_unmatch, p_ws, v_line.id, v_invoice.id, p_payment_ledger_id, v_pay.amount_cents,
     v_pay.resolution, case when v_named then v_line.matched_by_member_id else v_event.actor_member_id end,
     case when v_named and v_pay.booked_at is null then v_line.matched_at else v_pay.matched_at end, v_pay.event_id, v_reversal,
     p_reason, p_request_id, p_me);
  delete from public.invoice_match_payments
   where invoice_id = v_invoice.id and payment_ledger_id = p_payment_ledger_id;
  -- The last payment of the invoice: the match goes. Otherwise the match is
  -- what the remaining payments make it, as match_invoice builds it:
  -- their sum, and the latest one's link, event, note and date. Less than the
  -- total is a part payment, accepted as such.
  if v_rest.invoice_id is null then
    delete from public.invoice_matches where invoice_id = v_invoice.id;
  else
    update public.invoice_matches
       set paid_cents = paid_cents - v_pay.amount_cents,
           resolution = case when paid_cents - v_pay.amount_cents < v_invoice.total_cents
                             then 'under_accepted' else v_rest.resolution end,
           note = coalesce(nullif(v_rest.note, ''), p_reason),
           payment_ledger_id = v_rest.payment_ledger_id,
           event_id = v_rest.event_id,
           by_name = v_rest.by_name,
           matched_at = v_rest_at
     where invoice_id = v_invoice.id;
  end if;
  -- The line names the latest invoice its own payment still pays, or none. Another part gone changes nothing there.
  if v_named then
    select p.invoice_id, e.actor_member_id, coalesce(p.booked_at, p.matched_at) into v_next, v_next_by, v_next_at
      from public.invoice_match_payments p left join public.events e on e.id = p.event_id
     where p.payment_ledger_id = p_payment_ledger_id
     order by coalesce(p.booked_at, p.matched_at) desc, p.id desc limit 1;
    update public.bank_statement_lines
       set invoice_id = v_next, matched_by_member_id = v_next_by, matched_at = v_next_at
     where id = v_line.id
    returning * into v_line;
  end if;
  return jsonb_build_object('id', v_line.id, 'invoice_id', v_invoice.id,
    'payment_ledger_id', p_payment_ledger_id, 'unmatch_id', v_unmatch,
    'remaining_cents', coalesce((select paid_cents from public.invoice_matches where invoice_id = v_invoice.id), 0),
    'status', public.bank_line_status(v_line));
end;
$function$
