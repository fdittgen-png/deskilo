-- SPDX-License-Identifier: AGPL-3.0-or-later
-- Written by scripts/function_snapshot.py from pg_get_functiondef: never edited by hand (#4397).
CREATE OR REPLACE FUNCTION public.purchase_obligation_invoice(p_ob purchase_obligations)
 RETURNS jsonb
 LANGUAGE sql
 STABLE SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
  select jsonb_build_object('id', i.id, 'number', i.number, 'issued_at', i.issued_at, 'total_cents', i.total_cents)
    from public.invoices i
   where i.id = public.credit_held_by(p_ob.legacy_member_credit_id)
     -- a claim paid back whole before the month was invoiced is settled by its payments
     and exists (select 1 from public.ledger_entries c
                  where c.id = p_ob.legacy_member_credit_id and c.amount_cents > public.purchase_credit_paid(c.id));
$function$
