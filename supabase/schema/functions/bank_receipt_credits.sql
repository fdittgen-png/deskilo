-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.bank_receipt_credits(p_ledger_id uuid)
 RETURNS TABLE(ledger_id uuid, waiting boolean)
 LANGUAGE sql
 STABLE ROWS 1
 SET search_path TO 'public'
AS $function$
  with recursive credits(ledger_id, waiting) as (
    -- union drops a repeated row, so the walk always ends
    select p_ledger_id, false where p_ledger_id is not null
    union
    select p.credit_ledger_id, c.waiting or coalesce(e.status = 'pending', false)
      from credits c
      join public.invoice_match_payments p on p.payment_ledger_id = c.ledger_id
      left join public.events e on e.id = p.event_id
     where p.credit_ledger_id is not null
  )
  select c.ledger_id, c.waiting from credits c;
$function$
