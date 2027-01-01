-- SPDX-License-Identifier: AGPL-3.0-or-later
-- risk: additive
-- apps: additive
--
-- What the bank says of the payment of an invoice (bank_line_facts: value date and reference) is asked once for every paid invoice of
-- an accounting file. Payment, collective payment and refund stood in one condition, so that the movements of the business were all
-- read for each invoice: 250 invoices paid by 250 movements took 26 seconds, and twice as many four times as long. Each of the three
-- ways now goes by its own index. What is answered does not change: the facts of the one movement, and nothing where there are several.

-- restates 1377
create or replace function public.bank_line_facts(p_workspace_id uuid, p_invoice_id uuid)
returns jsonb language sql stable set search_path to 'public' as $function$
  with paid as (
    select p.payment_ledger_id from public.invoice_match_payments p
     where p.workspace_id = p_workspace_id and p.invoice_id = p_invoice_id and p.payment_ledger_id is not null
  ), lines as (
    -- each way from the invoice to its movement has an index; asked in one condition, every movement was read for each invoice
    select l.id, l.value_date, l.reference from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.payment_ledger_id in (select payment_ledger_id from paid)
    union
    select l.id, l.value_date, l.reference from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id
       and l.id in (select r.line_id from public.bank_line_receipts r where r.payment_ledger_id in (select payment_ledger_id from paid))
    union
    -- a movement that paid one part of several says nothing about the credit note as a whole
    select l.id, l.value_date, l.reference from public.bank_statement_lines l
     where l.workspace_id = p_workspace_id and l.amount_cents < 0 and l.invoice_id = p_invoice_id
       and (l.refund_id is null
            or -l.amount_cents = (select x.paid_cents - coalesce((select sum(r.amount_cents)
                                           from public.credit_note_refunds r
                                          where r.invoice_id = x.invoice_id and r.status = 'confirmed'
                                            and r.way = 'credit'), 0)
                                    from public.invoice_matches x where x.invoice_id = p_invoice_id))
  )
  select case when (select count(*) from lines) = 1 then
    (select jsonb_build_object('value_date', value_date)
            || case when reference <> '' then jsonb_build_object('bank_reference', reference) else '{}'::jsonb end
       from lines)
  else '{}'::jsonb end;
$function$;
revoke execute on function public.bank_line_facts(uuid, uuid) from public, anon;

select public.set_deskilo_schema_version(1594);
