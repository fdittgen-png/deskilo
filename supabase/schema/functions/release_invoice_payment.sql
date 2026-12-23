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
begin
  select * into v_event from public.events where id = p_event_id;
  if v_event.id is null then return; end if;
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
  if coalesce(v_event.payload->>'kind', '') = 'settlement' then
    v_settlement := (v_event.payload->>'invoice_id')::uuid;
    update public.invoices set settled_by_invoice_id = null
      where settled_by_invoice_id = v_settlement;
    update public.invoices
       set voided_at = now(), voided_by_name = 'validation'
     where id = v_settlement and voided_at is null;
  end if;
end;
$function$
