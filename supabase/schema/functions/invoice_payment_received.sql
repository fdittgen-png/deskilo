-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.invoice_payment_received(p_invoice uuid)
 RETURNS boolean
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select exists (
    select 1
      from public.invoices i
      join public.payment_intents pi
        on pi.workspace_id = i.workspace_id and pi.member_id = any (public.member_records(public.member_record_kept(i.member_id)))
      join public.ledger_entries l on l.id = pi.ledger_entry_id
     where i.id = p_invoice
       and pi.status = 'captured'
       and i.id = any (pi.claimed_invoice_ids)
       and not coalesce(pi.claim_outcome -> 'applied'
             @> jsonb_build_array(jsonb_build_object('invoice_id', p_invoice)), false)
       and not exists (select 1 from public.ledger_credit_moves cm where cm.from_credit_id = l.id)
       and l.amount_cents - public.payment_used_cents(l.id) > 0)
  or exists (
    select 1
      from public.invoices i
      join public.events e
        on e.workspace_id = i.workspace_id and e.type = 'payment' and e.status = 'confirmed'
      join public.ledger_entries l
        on l.event_id = e.id and l.kind = 'credit' and l.category = 'payment'
     where i.id = p_invoice
       and jsonb_typeof(e.payload -> 'claim') = 'array'
       and e.payload -> 'claim' @> jsonb_build_array(jsonb_build_object('invoice_id', p_invoice))
       and not coalesce(e.payload -> 'claim_outcome' -> 'applied'
             @> jsonb_build_array(jsonb_build_object('invoice_id', p_invoice)), false)
       and not exists (select 1 from public.ledger_credit_moves cm where cm.from_credit_id = l.id)
       and l.amount_cents - public.payment_used_cents(l.id) > 0);
$function$
