-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.release_invoice_payment(p_event_id uuid)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_event public.events;
  v_settlement uuid;
  v_taken_by text;
  v_line uuid;
  v_payments uuid[];
begin
  select * into v_event from public.events where id = p_event_id;
  if v_event.id is null then return; end if;
  -- The movement of a refused part is locked before the parts, in the order of the matching.
  v_payments := array(select p.payment_ledger_id from public.invoice_match_payments p where p.event_id = p_event_id);
  select l.id into v_line from public.bank_statement_lines l
   where l.workspace_id = v_event.workspace_id
     and (l.payment_ledger_id = any (v_payments)
          or l.id in (select r.line_id from public.bank_line_receipts r where r.payment_ledger_id = any (v_payments)))
   for update;
  -- Deleting a credit deletes the parts it pays: an invoice that has one would lose its money without a word.
  v_taken_by := public.match_credit_taken_by(p_event_id);
  if v_taken_by is not null then
    perform public.refuse('DKI13', jsonb_build_object('number', v_taken_by),
      'the credit of this payment already pays an invoice: undo that first');
  end if;
  delete from public.ledger_entries
    where id = (select credit_ledger_id from public.invoice_matches
                 where event_id = p_event_id);
  delete from public.invoice_matches where event_id = p_event_id;
  delete from public.ledger_entries
    where id in (select credit_ledger_id
                   from public.invoice_match_payments
                  where event_id = p_event_id
                    and credit_ledger_id is not null);
  delete from public.invoice_match_payments where event_id = p_event_id;
  -- Of a movement spread over several customers, a refused part leaves its amount on the movement. In a closed period
  -- of the books nothing is taken back: the payment stays that customer's credit.
  if v_line is not null and v_event.actor_member_id is not null and not public.book_period_closed(v_event.workspace_id,
       (select value_date from public.bank_statement_lines where id = v_line)) then
    perform public.bank_line_take_back_idle(v_event.workspace_id, v_event.actor_member_id, v_line, v_payments, 'not approved', p_event_id);
  end if;
  if coalesce(v_event.payload->>'kind', '') = 'settlement' then
    v_settlement := (v_event.payload->>'invoice_id')::uuid;
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = v_settlement;
    update public.invoices
       set voided_at = public.business_now(v_event.workspace_id), voided_by_name = 'validation'
     where id = v_settlement and voided_at is null;
  end if;
end;
$function$
