-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.payment_left_cents(p_ledger_id uuid)
 RETURNS bigint
 LANGUAGE sql
 STABLE
 SET search_path TO 'public'
AS $function$
  select case
           when exists (select 1 from public.ledger_credit_moves m
                         where le.id in (m.from_credit_id, m.reversal_ledger_id)) then 0
           when le.allocation_mode = 'legacy' and exists (
                  select 1 from public.invoices i
                   where i.member_id = le.member_id and i.period = le.period
                     and i.voided_at is null and i.issued_at > le.created_at) then 0
           else le.amount_cents - public.payment_used_cents(le.id)
         end::bigint
    from public.ledger_entries le where le.id = p_ledger_id and le.kind = 'credit';
$function$
