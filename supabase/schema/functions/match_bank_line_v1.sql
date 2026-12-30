-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.match_bank_line_v1(p_line_id uuid, p_invoice_id uuid, p_resolution text, p_note text DEFAULT ''::text)
 RETURNS jsonb
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
declare
  v_ws uuid;
  v_line public.bank_statement_lines;
  v_invoice public.invoices;
  v_me uuid;
  v_ledger uuid;
  v_ledger_member uuid;
begin
  -- Authorised first, locked after: an unknown line reads as one the
  -- caller may not act on.
  select workspace_id into v_ws from public.bank_statement_lines where id = p_line_id;
  if v_ws is null then raise exception 'you may not do this for the bank statements' using errcode = '42501'; end if;
  v_me := public.bank_import_actor(v_ws, 'issueInvoices');
  select * into v_line from public.bank_statement_lines where id = p_line_id for update;
  if v_line.state = 'review' then
    raise exception 'this movement resembles another statement''s: review it first' using errcode = 'DKB02';
  end if;
  if v_line.state = 'duplicate' then
    raise exception 'a duplicate movement settles nothing' using errcode = 'DKB02';
  end if;
  -- #5136 L6, L8: a payout's arrival or a line set aside is reopened first.
  if v_line.state in ('payout', 'set_aside') then
    raise exception 'this movement was decided meanwhile: reopen it first' using errcode = 'DKB01';
  end if;
  if public.bank_line_deposited_cents(v_line.id) > 0 then
    raise exception 'this movement carries money brought to the bank from the till: undo that first' using errcode = 'DKB01';
  end if;
  if public.bank_line_refunded_cents(v_line.id) > 0 then
    raise exception 'this movement carries the refund of a supplier: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.payment_ledger_id is null and exists (select 1 from public.bank_line_entries_of(v_line.id)) then
    raise exception 'this movement carries a cost or an income: undo that first' using errcode = 'DKB01';
  end if;
  if v_line.amount_cents <= 0 then
    raise exception 'money out settles no invoice' using errcode = 'DKB02';
  end if;
  if public.bank_line_status(v_line) in ('matched', 'pending') then
    raise exception 'this movement already settles an invoice' using errcode = 'DKB01';
  end if;
  -- The invoice is locked too: two movements confirmed against it at once
  -- are measured one after the other against what is still due.
  select * into v_invoice from public.invoices
   where id = p_invoice_id and workspace_id = v_line.workspace_id for update;
  if v_invoice.id is null then
    raise exception 'unknown invoice' using errcode = 'DKB02';
  end if;
  if v_invoice.currency <> v_line.currency then
    raise exception 'the invoice is in another currency than the movement' using errcode = 'DKB02';
  end if;
  v_ledger := v_line.payment_ledger_id;
  if v_ledger is null then
    insert into public.ledger_entries
      (workspace_id, member_id, kind, category, amount_cents, description, period, occurred_on)
    values
      (v_line.workspace_id, public.member_record_kept(v_invoice.member_id), 'credit', 'payment', v_line.amount_cents::int,
       left(coalesce(nullif(v_line.reference, ''), nullif(v_line.end_to_end_id, ''),
                     nullif(v_line.remittance, ''), v_line.transaction_id), 200),
       to_char(v_line.value_date, 'YYYY-MM'), v_line.value_date)
    returning id into v_ledger;
  else
    select member_id into v_ledger_member from public.ledger_entries where id = v_ledger;
    if not coalesce(public.member_same_person(v_ledger_member, v_invoice.member_id), false) then
      raise exception 'this movement is recorded as another member''s payment' using errcode = 'DKB02';
    end if;
  end if;
  update public.bank_statement_lines
     set payment_ledger_id = v_ledger, invoice_id = p_invoice_id,
         matched_by_member_id = v_me, matched_at = public.business_now(v_ws)
   where id = p_line_id;
  perform public.match_invoice(p_invoice_id, v_ledger, p_resolution, coalesce(p_note, ''));
  select * into v_line from public.bank_statement_lines where id = p_line_id;
  return jsonb_build_object('id', v_line.id, 'invoice_id', p_invoice_id,
    'payment_ledger_id', v_ledger, 'status', public.bank_line_status(v_line));
end;
$function$
